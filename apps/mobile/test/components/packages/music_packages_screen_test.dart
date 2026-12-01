import 'dart:async';

import 'package:argy/components/packages/music_packages_screen.dart';
import 'package:argy/components/theme/build_argy_theme.dart';
import 'package:argy/domain/appearance/argy_accent_color.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/in_memory_library_ports.dart';
import '../../support/package_rig.dart';
import '../../support/package_test_data.dart';

Future<void> _pump(WidgetTester tester, PackageRig rig) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildArgyTheme(
        brightness: Brightness.dark,
        accent: ArgyAccentColor.pink,
      ),
      home: MusicPackagesScreen(
        packages: rig.services,
        library: rig.library,
        settings: rig.settings,
      ),
    ),
  );
}

void main() {
  testWidgets('importar: escolher o zip, marcar e confirmar', (tester) async {
    final rig = PackageRig([
      packageTrack('a', title: 'Primeira'),
      packageTrack('b', title: 'Segunda'),
    ])..picker.path = '/cache/p.zip';
    rig.files.files['/cache/p.zip'] = [1];
    await _pump(tester, rig);

    await tester.tap(find.text('Importar pacote'));
    await tester.pumpAndSettle();
    expect(find.text('Primeira'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('import-a')));
    await tester.pump();
    await tester.tap(find.text('Importar 1 faixa'));
    await tester.pumpAndSettle();

    expect(rig.library.items.map((i) => i.title), ['Segunda']);
    expect(find.text('1 faixa importada'), findsOneWidget);
    expect(rig.files.files.containsKey('/cache/p.zip'), isFalse);
  });

  testWidgets('importar: cancelar na seleção não adiciona nada', (
    tester,
  ) async {
    final rig = PackageRig([packageTrack('a')])..picker.path = '/cache/p.zip';
    rig.files.files['/cache/p.zip'] = [1];
    await _pump(tester, rig);

    await tester.tap(find.text('Importar pacote'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar importação'));
    await tester.pumpAndSettle();

    expect(rig.library.items, isEmpty);
    expect(find.text('Pacotes de música'), findsOneWidget);
    expect(rig.contents.isClosed, isTrue);
    expect(rig.files.files.containsKey('/cache/p.zip'), isFalse);
  });

  testWidgets('importar: arquivo inválido mostra o motivo', (tester) async {
    final rig = PackageRig([packageTrack('a')])..picker.path = '/cache/p.zip';
    rig.reader.error = const ArgyInvalidInputError(
      'O arquivo não é um pacote do Argy.',
    );
    await _pump(tester, rig);

    await tester.tap(find.text('Importar pacote'));
    await tester.pumpAndSettle();

    expect(find.text('Não foi possível abrir o pacote'), findsOneWidget);
    expect(find.textContaining('não é um pacote do Argy'), findsOneWidget);
  });

  testWidgets('exportar: escolher faixas cria o pacote e mostra o caminho', (
    tester,
  ) async {
    final rig = PackageRig(
      [],
      library: [sampleMediaItem('a', title: 'Faixa A')],
    );
    rig.files.files['/music/a.mp3'] = [1];
    await _pump(tester, rig);

    await tester.tap(find.text('Exportar músicas'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pick-a')));
    await tester.pump();
    await tester.tap(find.text('Exportar 1 faixa'));
    await tester.pumpAndSettle();

    expect(rig.writer.writes, hasLength(1));
    expect(find.text('Pacote criado com 1 faixa'), findsOneWidget);
    expect(find.textContaining('/music/Argy/Pacotes/argy-pacote-'), findsOne);
    await tester.tap(find.text('Fechar'));
    await tester.pump();
    expect(find.text('Pacote criado com 1 faixa'), findsNothing);
  });

  testWidgets('exportar: voltar sem escolher não faz nada', (tester) async {
    final rig = PackageRig([], library: [sampleMediaItem('a')]);
    await _pump(tester, rig);

    await tester.tap(find.text('Exportar músicas'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(rig.writer.writes, isEmpty);
  });

  testWidgets('lendo o pacote não há botão Cancelar que não faça nada', (
    tester,
  ) async {
    final rig = PackageRig([packageTrack('a')])..picker.path = '/cache/p.zip';
    rig.files.files['/cache/p.zip'] = [1];
    final gate = Completer<void>();
    rig.reader.gate = gate;
    await _pump(tester, rig);

    await tester.tap(find.text('Importar pacote'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Lendo pacote…'), findsOneWidget);
    expect(find.text('Cancelar'), findsNothing);
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Importar pacote'), findsWidgets);
  });

  testWidgets('durante a operação não dá para sair da tela', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final rig = PackageRig([], library: [sampleMediaItem('a')]);
    rig.files.files['/music/a.mp3'] = [1];
    final gate = rig.writer.gate = Completer<void>();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildArgyTheme(
          brightness: Brightness.dark,
          accent: ArgyAccentColor.pink,
        ),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute(
                builder: (_) => MusicPackagesScreen(
                  packages: rig.services,
                  library: rig.library,
                  settings: rig.settings,
                ),
              ),
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Exportar músicas'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pick-a')));
    await tester.pump();
    await tester.tap(find.text('Exportar 1 faixa'));
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const ValueKey('packages-progress')), findsOneWidget);
    await tester.binding.handlePopRoute();
    // A barra indeterminada anima sem parar: pumpAndSettle nunca terminaria.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Pacotes de música'), findsOneWidget);
    expect(find.text('abrir'), findsNothing);

    gate.complete();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('abrir'), findsOneWidget);
  });
}
