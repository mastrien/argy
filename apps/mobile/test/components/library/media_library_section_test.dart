import 'package:argy/components/library/media_library_section.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/services/media_metadata_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_audio_file_store.dart';
import '../../support/fake_media_tools.dart';
import '../../support/in_memory_download_workspace.dart';
import '../../support/in_memory_library_ports.dart';
import '../../support/pump_with_argy_theme.dart';
import '../../support/test_playback.dart';

late PlayerRig _rig;

Future<InMemoryMediaLibrary> _pumpLibrary(
  WidgetTester tester, {
  MediaCategory category = MediaCategory.music,
  bool failsOnWrite = false,
}) async {
  final library = InMemoryMediaLibrary([
    sampleMediaItem('a', title: 'Alegria', author: 'Banda Sol'),
    sampleMediaItem('b', title: 'Brisa', author: 'Mar'),
    sampleMediaItem(
      'c',
      title: 'Conversa longa',
      durationSeconds: 3000,
      category: MediaCategory.podcast,
    ),
  ])..failsOnWrite = failsOnWrite;
  _rig = buildTestPlayback(library);
  addTearDown(_rig.controller.dispose);
  await pumpWithArgyTheme(
    tester,
    MediaLibrarySection(
      category: category,
      library: library,
      playlists: library,
      playback: _rig.controller,
      metadata: MediaMetadataEditor(
        library: library,
        tools: FakeMediaTools(InMemoryDownloadWorkspace()),
        files: FakeAudioFileStore(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return library;
}

Future<void> _openMenu(WidgetTester tester, String title) async {
  await tester.tap(find.byTooltip('Ações de $title'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('cada seção mostra só a sua categoria', (tester) async {
    await _pumpLibrary(tester);

    expect(find.text('Alegria'), findsOneWidget);
    expect(find.text('Brisa'), findsOneWidget);
    expect(find.text('Conversa longa'), findsNothing);
  });

  testWidgets('biblioteca vazia mostra mensagem', (tester) async {
    await _pumpLibrary(tester, category: MediaCategory.podcast);
    await tester.tap(find.byTooltip('Ações de Conversa longa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Excluir'));
    await tester.pumpAndSettle();

    expect(find.text('Nenhum item nesta biblioteca ainda.'), findsOneWidget);
  });

  testWidgets('busca filtra por título ou autor e avisa quando não acha', (
    tester,
  ) async {
    await _pumpLibrary(tester);

    await tester.enterText(find.byType(TextField), 'sol');
    await tester.pumpAndSettle();
    expect(find.text('Alegria'), findsOneWidget);
    expect(find.text('Brisa'), findsNothing);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('Nenhum resultado para a busca.'), findsOneWidget);
  });

  testWidgets('reclassificar tira o item da lista e grava como manual', (
    tester,
  ) async {
    final library = await _pumpLibrary(tester);

    await _openMenu(tester, 'Alegria');
    await tester.tap(find.text('Mover para Podcasts'));
    await tester.pumpAndSettle();

    expect(find.text('Alegria'), findsNothing);
    final moved = library.items.firstWhere((item) => item.id == 'a');
    expect(moved.category, MediaCategory.podcast);
    expect(moved.isCategoryManual, isTrue);
  });

  testWidgets('excluir remove o item e as entradas de playlist', (
    tester,
  ) async {
    final library = await _pumpLibrary(tester);
    await library.createPlaylist('p', 'Favoritas', 1);
    await library.addTrackToPlaylist('p', 'a');

    await _openMenu(tester, 'Alegria');
    await tester.tap(find.text('Excluir'));
    await tester.pumpAndSettle();

    expect(find.text('Alegria'), findsNothing);
    expect(library.tracksByPlaylist['p'], isEmpty);
  });

  testWidgets('adicionar à playlist escolhe entre as existentes', (
    tester,
  ) async {
    final library = await _pumpLibrary(tester);
    await library.createPlaylist('p', 'Favoritas', 1);

    await _openMenu(tester, 'Brisa');
    await tester.tap(find.text('Adicionar à playlist'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Favoritas'));
    await tester.pumpAndSettle();

    expect(library.tracksByPlaylist['p'], ['b']);
  });

  testWidgets('sem playlists o diálogo orienta a criar uma', (tester) async {
    await _pumpLibrary(tester);

    await _openMenu(tester, 'Brisa');
    await tester.tap(find.text('Adicionar à playlist'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Crie uma playlist'), findsOneWidget);
  });

  testWidgets('falha de banco aparece num alerta e a lista é mantida', (
    tester,
  ) async {
    await _pumpLibrary(tester, failsOnWrite: true);

    await _openMenu(tester, 'Alegria');
    await tester.tap(find.text('Excluir'));
    await tester.pumpAndSettle();

    expect(find.text('Operação não concluída'), findsOneWidget);
    expect(find.text('banco indisponível'), findsOneWidget);
    expect(find.text('Alegria'), findsOneWidget);
  });

  testWidgets('tocar no item inicia a reprodução a partir dele', (
    tester,
  ) async {
    await _pumpLibrary(tester);

    await tester.tap(find.text('Brisa'));
    await tester.pumpAndSettle();

    expect(_rig.controller.currentTrack!.id, 'b');
    expect(_rig.controller.queue.orderedTracks.map((t) => t.id), ['a', 'b']);
    expect(_rig.player.loadedFiles, ['/music/b.mp3']);
  });

  testWidgets('tocar em seguida e adicionar ao fim montam a fila', (
    tester,
  ) async {
    await _pumpLibrary(tester);
    await _rig.controller.playTracks([sampleMediaItem('x')]);

    await _openMenu(tester, 'Alegria');
    await tester.tap(find.text('Adicionar ao fim da fila'));
    await tester.pumpAndSettle();
    await _openMenu(tester, 'Brisa');
    await tester.tap(find.text('Tocar em seguida'));
    await tester.pumpAndSettle();

    expect(_rig.controller.queue.orderedTracks.map((t) => t.id), [
      'x',
      'b',
      'a',
    ]);
    expect(_rig.controller.currentTrack!.id, 'x');
  });
}
