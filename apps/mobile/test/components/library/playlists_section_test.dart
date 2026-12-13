import 'dart:async';

import 'package:argy/components/library/playlists_controller.dart';
import 'package:argy/components/library/playlists_section.dart';
import 'package:argy/components/media/playlist_cover_mosaic.dart';
import 'package:argy/components/player/playback_controller.dart';
import 'package:argy/components/sync/peer_download_scope.dart';
import 'package:argy/components/theme/build_argy_theme.dart';
import 'package:argy/domain/appearance/argy_accent_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/entry_test_data.dart';
import '../../support/fake_peer_download.dart';
import '../../support/in_memory_library_ports.dart';
import '../../support/pump_with_argy_theme.dart';
import '../../support/test_playback.dart';

PlayerRig? _rig;

PlaybackController _playback(InMemoryMediaLibrary library) {
  _rig = buildTestPlayback(library);
  addTearDown(_rig!.controller.dispose);
  return _rig!.controller;
}

Future<InMemoryMediaLibrary> _pumpPlaylists(WidgetTester tester) async {
  final library = InMemoryMediaLibrary([
    sampleMediaItem('a', title: 'Alegria'),
    sampleMediaItem('b', title: 'Brisa'),
  ]);
  await pumpWithArgyTheme(
    tester,
    PlaylistsSection(
      playlists: library,
      library: library,
      playback: _playback(library),
    ),
  );
  await tester.pumpAndSettle();
  return library;
}

void main() {
  testWidgets('estado vazio e criação de playlist', (tester) async {
    final library = await _pumpPlaylists(tester);
    expect(find.text('Nenhuma playlist criada ainda.'), findsOneWidget);

    await tester.tap(find.text('Nova playlist'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '  Estudo ');
    await tester.tap(find.text('Criar'));
    await tester.pumpAndSettle();

    expect(find.text('Estudo'), findsOneWidget);
    expect(find.text('0 faixas'), findsOneWidget);
    expect(library.playlists.single.name, 'Estudo');
  });

  testWidgets('nome vazio mostra o erro de domínio', (tester) async {
    final library = await _pumpPlaylists(tester);
    library.failsOnWrite = true;

    await tester.tap(find.text('Nova playlist'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Criar'));
    await tester.pumpAndSettle();

    expect(find.text('banco indisponível'), findsOneWidget);
  });

  testWidgets('abre a playlist, remove faixa e volta', (tester) async {
    final library = await _pumpPlaylists(tester);
    await library.createPlaylist('p', 'Favoritas', 1);
    await library.addTrackToPlaylist('p', 'a');
    await library.addTrackToPlaylist('p', 'b');
    await tester.pumpWidget(const SizedBox());
    await pumpWithArgyTheme(
      tester,
      PlaylistsSection(
        playlists: library,
        library: library,
        playback: _playback(library),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('2 faixas'), findsOneWidget);
    await tester.tap(find.text('Favoritas'));
    await tester.pumpAndSettle();
    expect(find.text('Alegria'), findsOneWidget);

    await tester.tap(find.byTooltip('Ações de Alegria'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remover da playlist'));
    await tester.pumpAndSettle();
    expect(find.text('Alegria'), findsNothing);
    expect(find.text('Brisa'), findsOneWidget);

    await tester.tap(find.byTooltip('Voltar às playlists'));
    await tester.pumpAndSettle();
    expect(find.text('1 faixas'), findsOneWidget);
  });

  test('leitura atrasada não troca as faixas de outra playlist', () async {
    final library = InMemoryMediaLibrary([
      sampleMediaItem('a'),
      sampleMediaItem('b'),
    ]);
    final first = await library.createPlaylist('p', 'Primeira', 1);
    final other = await library.createPlaylist('q', 'Outra', 2);
    await library.addTrackToPlaylist('q', 'b');
    final controller = PlaylistsController(library);
    addTearDown(controller.dispose);
    await controller.open(first);

    final gate = library.trackListGates['p'] = Completer<void>();
    final adding = controller.addTracks('p', ['a']);
    await pumpEventQueue();
    await controller.open(other);
    gate.complete();
    await adding;

    expect(controller.opened!.id, 'q');
    expect(controller.openedTracks.map((track) => track.id), ['b']);
    expect(controller.isAddingTracks, isFalse);
  });

  testWidgets('o fim de um download não reabre a playlist anterior', (
    tester,
  ) async {
    final rig = PeerDownloadRig();
    await rig.pair();
    rig.media.items.add(entryItem('a'));
    rig.computerHas(['a']);
    await rig.media.createPlaylist('p', 'Alfa', 1);
    await rig.media.createPlaylist('q', 'Beta', 2);
    await rig.media.addTrackToPlaylist('p', 'a');
    final gate = rig.transfers.gate = Completer<void>();
    await tester.pumpWidget(
      PeerDownloadScope(
        downloader: rig.downloader,
        child: MaterialApp(
          theme: buildArgyTheme(
            brightness: Brightness.dark,
            accent: ArgyAccentColor.pink,
          ),
          home: Scaffold(
            body: PlaylistsSection(
              playlists: rig.media,
              library: rig.media,
              playback: _playback(rig.media),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alfa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Faixa a'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Baixar do computador'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Voltar às playlists'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Beta'));
    await tester.pumpAndSettle();
    gate.complete();
    await tester.pumpAndSettle();

    expect(rig.media.items.single.hasLocalAudio, isTrue);
    expect(find.text('Beta'), findsOneWidget);
    expect(find.text('Alfa'), findsNothing);
  });

  test('reler uma playlist que já não está aberta não a reabre', () async {
    final library = InMemoryMediaLibrary([sampleMediaItem('a')]);
    final first = await library.createPlaylist('p', 'Primeira', 1);
    final other = await library.createPlaylist('q', 'Outra', 2);
    final controller = PlaylistsController(library);
    addTearDown(controller.dispose);
    await controller.open(first);
    await controller.open(other);

    await controller.reloadIfOpen('p');
    expect(controller.opened!.id, 'q');

    await library.addTrackToPlaylist('q', 'a');
    await controller.reloadIfOpen('q');
    expect(controller.openedTracks.map((track) => track.id), ['a']);
  });

  testWidgets('excluir playlist a retira da lista', (tester) async {
    final library = await _pumpPlaylists(tester);
    await library.createPlaylist('p', 'Favoritas', 1);
    await tester.pumpWidget(const SizedBox());
    await pumpWithArgyTheme(
      tester,
      PlaylistsSection(
        playlists: library,
        library: library,
        playback: _playback(library),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Excluir Favoritas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Excluir playlist'));
    await tester.pumpAndSettle();

    expect(find.text('Favoritas'), findsNothing);
    expect(library.playlists, isEmpty);
  });

  testWidgets('tocar numa faixa da playlist toca a playlist com seu nome', (
    tester,
  ) async {
    final library = await _pumpPlaylists(tester);
    await library.createPlaylist('p', 'Favoritas', 1);
    await library.addTrackToPlaylist('p', 'a');
    await library.addTrackToPlaylist('p', 'b');
    await tester.pumpWidget(const SizedBox());
    await pumpWithArgyTheme(
      tester,
      PlaylistsSection(
        playlists: library,
        library: library,
        playback: _playback(library),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Favoritas'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Brisa'));
    await tester.pumpAndSettle();

    final controller = _rig!.controller;
    expect(controller.currentTrack!.id, 'b');
    expect(controller.queue.activePlaylistName, 'Favoritas');
    expect(controller.queue.orderedTracks.map((t) => t.id), ['a', 'b']);
  });

  testWidgets(
    'exibe mosaico das 4 primeiras músicas na lista e atualiza na playlist aberta',
    (tester) async {
      final library = InMemoryMediaLibrary([
        for (final id in ['a', 'b', 'c', 'd', 'e'])
          sampleMediaItem(id, title: 'Faixa $id'),
      ]);
      await library.createPlaylist('p', 'Mix', 1);
      await library.addTracksToPlaylist('p', ['a', 'b', 'c', 'd', 'e']);
      await pumpWithArgyTheme(
        tester,
        PlaylistsSection(
          playlists: library,
          library: library,
          playback: _playback(library),
        ),
      );
      await tester.pumpAndSettle();

      final summaryMosaic = tester.widget<PlaylistCoverMosaic>(
        find.byType(PlaylistCoverMosaic),
      );
      expect(summaryMosaic.covers, hasLength(4));

      await tester.tap(find.text('Mix'));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<PlaylistCoverMosaic>(find.byType(PlaylistCoverMosaic))
            .covers,
        hasLength(4),
      );

      for (final id in ['a', 'b']) {
        await tester.tap(find.byTooltip('Ações de Faixa $id'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Remover da playlist'));
        await tester.pumpAndSettle();
      }

      expect(
        tester
            .widget<PlaylistCoverMosaic>(find.byType(PlaylistCoverMosaic))
            .covers,
        hasLength(3),
      );

      await tester.tap(find.byTooltip('Voltar às playlists'));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<PlaylistCoverMosaic>(find.byType(PlaylistCoverMosaic))
            .covers,
        hasLength(3),
      );
    },
  );

  testWidgets('tocar em seguida dentro da playlist coloca logo apos a atual', (
    tester,
  ) async {
    final library = InMemoryMediaLibrary([
      sampleMediaItem('a', title: 'Alegria'),
      sampleMediaItem('b', title: 'Brisa'),
      sampleMediaItem('c', title: 'Canto'),
    ]);
    await library.createPlaylist('p', 'Favoritas', 1);
    await library.addTracksToPlaylist('p', ['a', 'b', 'c']);
    await pumpWithArgyTheme(
      tester,
      PlaylistsSection(
        playlists: library,
        library: library,
        playback: _playback(library),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Favoritas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alegria'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Ações de Canto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tocar em seguida'));
    await tester.pumpAndSettle();

    final controller = _rig!.controller;
    expect(controller.currentTrack!.id, 'a');
    expect(controller.queue.orderedTracks.map((t) => t.id), ['a', 'c', 'b']);
  });

  testWidgets(
    'tocar em seguida com fila vazia inicia e adicionar ao fim enfileira no fim',
    (tester) async {
      final library = InMemoryMediaLibrary([
        sampleMediaItem('a', title: 'Alegria'),
        sampleMediaItem('b', title: 'Brisa'),
        sampleMediaItem('c', title: 'Canto'),
      ]);
      await library.createPlaylist('p', 'Favoritas', 1);
      await library.addTracksToPlaylist('p', ['a', 'b', 'c']);
      await pumpWithArgyTheme(
        tester,
        PlaylistsSection(
          playlists: library,
          library: library,
          playback: _playback(library),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Favoritas'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Ações de Brisa'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tocar em seguida'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Ações de Alegria'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tocar em seguida'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Ações de Canto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Adicionar ao fim da fila'));
      await tester.pumpAndSettle();

      final controller = _rig!.controller;
      expect(controller.currentTrack!.id, 'b');
      expect(controller.queue.orderedTracks.map((t) => t.id), ['b', 'a', 'c']);
    },
  );
}
