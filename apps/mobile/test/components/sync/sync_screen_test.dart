import 'dart:async';

import 'package:argy/components/sync/sync_screen.dart';
import 'package:argy/components/sync/sync_scanner_screen.dart';
import 'package:argy/components/theme/build_argy_theme.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/sync/sync_library.dart';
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
  late InMemorySyncLibrary phone;

  setUp(() {
    client = FakeSyncServerClient()..answers[_physical] = sampleServerInfo;
    store = InMemorySyncPairingStore();
    phone = InMemorySyncLibrary();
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
          runner: buildFakeSyncRunner(
            client: client,
            pairings: store,
            library: phone,
          ),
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
      expect(find.textContaining('não é criptografado'), findsOneWidget);
    });
  }

  testWidgets('confere a conexão ao abrir, testa de novo e despareia', (
    tester,
  ) async {
    await SyncConnection(client: client, store: store).pair(sampleSyncQr);
    client.answers.clear();

    await pumpScreen(tester);

    expect(find.text('Pareado, mas fora de alcance'), findsOneWidget);
    expect(find.text('Não foi possível sincronizar'), findsOneWidget);

    client.answers[_physical] = sampleServerInfo;
    await tap(tester, 'Testar conexão');
    expect(find.text('Conectado em 192.168.0.10'), findsOneWidget);
    expect(find.text('Não foi possível sincronizar'), findsNothing);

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

    expect(find.text('Não foi possível sincronizar'), findsOneWidget);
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

  testWidgets('perde o alcance ao testar e trava os botões enquanto procura', (
    tester,
  ) async {
    await SyncConnection(client: client, store: store).pair(sampleSyncQr);
    await pumpScreen(tester);
    expect(find.text('Conectado em 192.168.0.10'), findsOneWidget);

    client
      ..answers.clear()
      ..gate = Completer<void>();
    await tester.tap(find.text('Testar conexão'));
    await tester.pump();

    expect(find.text('Procurando o computador'), findsOneWidget);
    final buttons = tester.widgetList<ButtonStyleButton>(
      find.byWidgetPredicate((widget) => widget is ButtonStyleButton),
    );
    expect(buttons.map((button) => button.onPressed), everyElement(isNull));

    client.gate?.complete();
    await tester.pumpAndSettle();
    expect(find.text('Pareado, mas fora de alcance'), findsOneWidget);
  });

  testWidgets('um código lido durante o voltar não fecha a tela de baixo', (
    tester,
  ) async {
    await pumpScreen(tester);
    await tap(tester, 'Ler QR do computador');

    await tester.tap(find.byType(BackButton));
    await tester.pump(const Duration(milliseconds: 20));
    await tester.tap(find.text('Simular leitura'), warnIfMissed: false);
    tester
        .widget<TextButton>(find.widgetWithText(TextButton, 'Simular leitura'))
        .onPressed!();
    await tester.pumpAndSettle();

    expect(find.byType(SyncScreen), findsOneWidget);
    expect(client.requested, isEmpty);
  });

  testWidgets('sincroniza e diz o que mudou', (tester) async {
    await SyncConnection(client: client, store: store).pair(sampleSyncQr);
    await pumpScreen(tester);

    await tap(tester, 'Sincronizar agora');
    expect(find.text('Os dois aparelhos já estavam iguais.'), findsOneWidget);

    client.unknownIds = ['x'];
    phone.library = const SyncLibrary(
      playlists: [
        SyncPlaylist(
          id: 'p',
          name: 'Viagem',
          createdAtEpochMs: 1,
          trackIds: [],
        ),
      ],
    );
    await tap(tester, 'Sincronizar agora');
    expect(find.text('Sincronizado em parte: tente de novo'), findsOneWidget);
    expect(find.textContaining('Outras mudanças: 1'), findsOneWidget);
  });

  testWidgets('avisa quando só o tempo ouvido ficou de fora', (tester) async {
    await SyncConnection(client: client, store: store).pair(sampleSyncQr);
    await pumpScreen(tester);
    client.listeningFailure = const ArgyNetworkError('caiu');

    await tap(tester, 'Sincronizar agora');

    expect(find.text('Sincronizado'), findsOneWidget);
    expect(
      find.textContaining('O tempo ouvido não foi sincronizado'),
      findsOneWidget,
    );
  });

  testWidgets('mostra a falha da sincronização', (tester) async {
    await SyncConnection(client: client, store: store).pair(sampleSyncQr);
    await pumpScreen(tester);
    phone.failure = const ArgyPersistenceError('banco travado');

    await tap(tester, 'Sincronizar agora');

    expect(find.text('Não foi possível sincronizar'), findsOneWidget);
    expect(find.text('banco travado'), findsOneWidget);
    expect(find.text('Sincronizado'), findsNothing);
  });
}
