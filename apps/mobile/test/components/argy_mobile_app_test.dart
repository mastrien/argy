import 'package:argy/components/argy_mobile_app.dart';
import 'package:argy/components/theme/appearance_controller.dart';
import 'package:argy/components/theme/argy_smooth_palette.dart';
import 'package:argy/domain/appearance/argy_accent_color.dart';
import 'package:argy/domain/appearance/appearance_preferences.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/mobile_runtime_health.dart';
import 'package:argy/services/sync/peer_downloader.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_peer_download.dart';
import '../support/in_memory_appearance_adapter.dart';
import '../support/in_memory_library_ports.dart';
import '../support/test_services.dart';
import '../support/pump_with_argy_theme.dart';

Future<InMemoryAppearanceAdapter> _pumpAppOnSettings(
  WidgetTester tester, {
  bool failsOnSave = false,
  PeerDownloader? peer,
}) async {
  // A tela de Ajustes ficou longa; uma janela alta mantém tudo montado.
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final adapter = InMemoryAppearanceAdapter()..failsOnSave = failsOnSave;
  await tester.pumpWidget(
    ArgyMobileApp(
      health: evaluateMobileRuntimeHealth('9.8.7'),
      appearance: AppearanceController(adapter),
      services: buildTestServices(peer: peer),
    ),
  );
  await tester.tap(find.text('Ajustes'));
  await tester.pumpAndSettle();
  return adapter;
}

ThemeData _activeTheme(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(NavigationBar)));

Future<void> _tapAccent(WidgetTester tester, ArgyAccentColor accent) async {
  final swatch = find.byKey(ValueKey('accent-${accent.name}'));
  await tester.ensureVisible(swatch);
  await tester.tap(swatch);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('sobe em Downloads com o estado vazio e o campo de link', (
    tester,
  ) async {
    await tester.pumpWidget(
      ArgyMobileApp(
        health: evaluateMobileRuntimeHealth('9.8.7'),
        appearance: AppearanceController(InMemoryAppearanceAdapter()),
        services: buildTestServices(),
      ),
    );

    expect(find.textContaining('Nenhum download ainda'), findsOneWidget);
  });

  testWidgets('Ajustes abre a tela de estatísticas e volta', (tester) async {
    await _pumpAppOnSettings(tester);

    await tester.tap(find.text('Estatísticas de áudio'));
    await tester.pumpAndSettle();
    expect(find.text('Nada ouvido neste período ainda.'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Estatísticas de áudio'), findsOneWidget);
  });

  testWidgets('Ajustes abre a tela de pacotes de música e volta', (
    tester,
  ) async {
    await _pumpAppOnSettings(tester);
    final item = find.text('Pacotes de música');
    await tester.ensureVisible(item);

    await tester.tap(item);
    await tester.pumpAndSettle();
    expect(find.text('Exportar músicas'), findsOneWidget);
    expect(find.text('Importar pacote'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Pacotes de música'), findsOneWidget);
  });

  testWidgets('Ajustes abre a tela de deduplicar músicas e volta', (
    tester,
  ) async {
    await _pumpAppOnSettings(tester);
    final item = find.text('Deduplicar músicas');
    await tester.ensureVisible(item);

    await tester.tap(item);
    await tester.pumpAndSettle();
    expect(find.text('Verificar duplicatas'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Deduplicar músicas'), findsOneWidget);
  });

  testWidgets('Ajustes abre a tela de sincronização e volta', (tester) async {
    await _pumpAppOnSettings(tester);
    final item = find.text('Sincronizar com o computador');
    await tester.ensureVisible(item);

    await tester.tap(item);
    await tester.pumpAndSettle();
    expect(find.text('Ler QR do computador'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Biblioteca e playlists pela rede local'), findsOneWidget);
  });

  testWidgets('Ajustes abre as músicas presentes em um só aparelho', (
    tester,
  ) async {
    final rig = PeerDownloadRig();
    await rig.pair();
    await _pumpAppOnSettings(tester, peer: rig.downloader);
    final item = find.text('Músicas em um só aparelho');
    await tester.ensureVisible(item);

    await tester.tap(item);
    await tester.pumpAndSettle();

    expect(find.text('Só no computador (0)'), findsOneWidget);
  });

  testWidgets('cada uma das 7 cores atualiza o tema e é gravada', (
    tester,
  ) async {
    final adapter = await _pumpAppOnSettings(tester);

    for (final accent in ArgyAccentColor.values.reversed) {
      await _tapAccent(tester, accent);

      expect(
        _activeTheme(tester).extension<ArgySmoothPalette>()!.brand,
        paletteFor(Brightness.dark, accent).brand,
        reason: accent.name,
      );
      expect(adapter.stored.accentColor, accent);
    }
    expect(find.text('Versão 9.8.7'), findsOneWidget);
  });

  testWidgets('alterna entre escuro e claro na hora e grava', (tester) async {
    final adapter = await _pumpAppOnSettings(tester);
    expect(_activeTheme(tester).brightness, Brightness.dark);

    await tester.tap(find.text('Claro'));
    await tester.pumpAndSettle();

    expect(_activeTheme(tester).brightness, Brightness.light);
    expect(
      _activeTheme(tester).scaffoldBackgroundColor,
      paletteFor(Brightness.light).background,
    );
    expect(adapter.stored.themeMode, ArgyThemeMode.light);

    await tester.tap(find.text('Escuro'));
    await tester.pumpAndSettle();

    expect(_activeTheme(tester).brightness, Brightness.dark);
  });

  testWidgets('falha ao gravar mantém a escolha e avisa', (tester) async {
    await _pumpAppOnSettings(tester, failsOnSave: true);

    await _tapAccent(tester, ArgyAccentColor.blue);

    expect(find.text('A aparência não foi persistida'), findsOneWidget);
    expect(find.text('disco cheio'), findsOneWidget);
    expect(
      _activeTheme(tester).colorScheme.primary,
      paletteFor(Brightness.dark, ArgyAccentColor.blue).brand,
    );
  });

  testWidgets('Músicas e Podcasts listam cada um a sua categoria', (
    tester,
  ) async {
    final library = InMemoryMediaLibrary([
      sampleMediaItem('a', title: 'Canção'),
      sampleMediaItem('b', title: 'Episódio', category: MediaCategory.podcast),
    ]);
    await tester.pumpWidget(
      ArgyMobileApp(
        health: evaluateMobileRuntimeHealth('9.8.7'),
        appearance: AppearanceController(InMemoryAppearanceAdapter()),
        services: buildTestServices(library: library),
      ),
    );

    await tester.tap(find.text('Músicas'));
    await tester.pumpAndSettle();
    expect(find.text('Canção'), findsOneWidget);
    expect(find.text('Episódio'), findsNothing);

    await tester.tap(find.text('Podcasts'));
    await tester.pumpAndSettle();
    expect(find.text('Episódio'), findsOneWidget);
    expect(find.text('Canção'), findsNothing);
  });

  testWidgets('a aba Playlists mostra as playlists existentes', (tester) async {
    final library = InMemoryMediaLibrary();
    await library.createPlaylist('p', 'Estudo', 1);
    await tester.pumpWidget(
      ArgyMobileApp(
        health: evaluateMobileRuntimeHealth('9.8.7'),
        appearance: AppearanceController(InMemoryAppearanceAdapter()),
        services: buildTestServices(library: library),
      ),
    );

    await tester.tap(find.text('Playlists'));
    await tester.pumpAndSettle();

    expect(find.text('Estudo'), findsOneWidget);
  });
}
