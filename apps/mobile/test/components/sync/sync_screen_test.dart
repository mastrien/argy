import 'package:argy/components/sync/sync_screen.dart';
import 'package:argy/components/sync/sync_scanner_screen.dart';
import 'package:argy/components/theme/build_argy_theme.dart';
import 'package:argy/domain/appearance/argy_accent_color.dart';
import 'package:argy/services/sync/sync_connection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_sync_ports.dart';

const String _physical = 'http://192.168.0.10:7420';

/// Cada toque entrega o mesmo código duas vezes, como a câmera faz.
Widget _fakeScanner(ValueChanged<String> onCode) => Center(
  child: TextButton(
    onPressed: () {
      onCode(sampleSyncQr);
      onCode(sampleSyncQr);
    },
    child: const Text('Simular leitura'),
  ),
);

void main() {
  late FakeSyncServerClient client;
  late InMemorySyncPairingStore store;

  setUp(() {
    client = FakeSyncServerClient()..answers[_physical] = sampleServerInfo;
    store = InMemorySyncPairingStore();
  });

  Future<void> pumpScreen(
    WidgetTester tester, {
    Brightness brightness = Brightness.dark,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildArgyTheme(
          brightness: brightness,
          accent: ArgyAccentColor.pink,
        ),
        home: SyncScreen(
          connection: SyncConnection(client: client, store: store),
          scannerBuilder: _fakeScanner,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  for (final brightness in Brightness.values) {
    testWidgets('pareia pela leitura do QR no tema ${brightness.name}', (
      tester,
    ) async {
      await pumpScreen(tester, brightness: brightness);
      expect(find.text('Desparear'), findsNothing);

      await tap(tester, 'Ler QR do computador');
      await tap(tester, 'Simular leitura');

      expect(find.byType(SyncScannerScreen), findsNothing);
      expect(find.text('PC da sala'), findsOneWidget);
      expect(find.text('Conectado em 192.168.0.10'), findsOneWidget);
    });
  }

  testWidgets('confere a conexão ao abrir, testa de novo e despareia', (
    tester,
  ) async {
    await SyncConnection(client: client, store: store).pair(sampleSyncQr);
    client.answers.clear();

    await pumpScreen(tester);

    expect(find.text('Pareado, mas fora de alcance'), findsOneWidget);
    expect(find.text('Sem conexão com o computador'), findsOneWidget);

    client.answers[_physical] = sampleServerInfo;
    await tap(tester, 'Testar conexão');
    expect(find.text('Conectado em 192.168.0.10'), findsOneWidget);
    expect(find.text('Sem conexão com o computador'), findsNothing);

    await tap(tester, 'Desparear');
    expect(store.pairing, isNull);
    expect(find.text('Ler QR do computador'), findsOneWidget);
  });

  testWidgets('explica quando o computador não responde à leitura', (
    tester,
  ) async {
    client.answers.clear();
    await pumpScreen(tester);

    await tap(tester, 'Ler QR do computador');
    await tap(tester, 'Simular leitura');

    expect(find.text('Sem conexão com o computador'), findsOneWidget);
    expect(find.text('Desparear'), findsNothing);
  });

  testWidgets('voltar da câmera sem ler não muda nada', (tester) async {
    await pumpScreen(tester);

    await tap(tester, 'Ler QR do computador');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(client.requested, isEmpty);
    expect(find.text('Ler QR do computador'), findsOneWidget);
  });
}
