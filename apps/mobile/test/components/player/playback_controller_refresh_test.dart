import 'dart:async';

import 'package:argy/components/player/playback_controller.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:argy/services/playback_position_saver.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_audio_player.dart';
import '../../support/in_memory_library_ports.dart';

void main() {
  late InMemoryMediaLibrary library;
  late FakeAudioPlayer player;
  late PlaybackController controller;

  setUp(() {
    library = InMemoryMediaLibrary([
      sampleMediaItem('a', title: 'A'),
      sampleMediaItem('b', title: 'B'),
    ]);
    player = FakeAudioPlayer();
    controller = PlaybackController(
      player: player,
      saver: PlaybackPositionSaver(library),
      random: () => 0.5,
    );
  });

  tearDown(() async {
    controller.dispose();
    await player.dispose();
  });

  Future<MediaItem> edit(String id) =>
      library.updateMediaMetadata(id, title: 'Novo $id', author: 'Col');

  test('faixa que toca é reaberta na mesma posição e segue tocando', () async {
    await controller.playTracks(library.items, startTrackId: 'a');
    player.emitPosition(42);
    await pumpEventQueue();

    await controller.refreshTrack(await edit('a'));

    expect(controller.currentTrack!.title, 'Novo a');
    expect(player.loadedFiles, hasLength(2));
    expect(player.startPositions.last, const Duration(seconds: 42));
    expect(player.playCalls, 2);
    expect(player.playing, isTrue);
  });

  test('faixa pausada é reaberta sem voltar a tocar', () async {
    await controller.playTracks(library.items, startTrackId: 'a');
    await controller.togglePlay();
    player.emitPosition(7);
    await pumpEventQueue();
    final playsBefore = player.playCalls;

    await controller.refreshTrack(await edit('a'));

    expect(player.loadedFiles, hasLength(2));
    expect(player.startPositions.last, const Duration(seconds: 7));
    expect(player.playCalls, playsBefore);
    expect(player.playing, isFalse);
  });

  test('outra faixa da fila só muda na fila, sem mexer no player', () async {
    await controller.playTracks(library.items, startTrackId: 'a');

    await controller.refreshTrack(await edit('b'));

    expect(player.loadedFiles, hasLength(1));
    expect(controller.queue.orderedTracks.map((t) => t.title), ['A', 'Novo b']);
    expect(controller.currentTrack!.id, 'a');
  });

  test('faixa fora da fila não faz nada', () async {
    await controller.playTracks([library.items.first]);
    final other = sampleMediaItem('z', title: 'Z');

    await controller.refreshTrack(other);

    expect(player.loadedFiles, hasLength(1));
    expect(controller.queue.tracks.map((t) => t.id), ['a']);
  });

  test('trocar de faixa durante a reabertura vence a reabertura', () async {
    await controller.playTracks(library.items, startTrackId: 'a');
    final gate = player.loadGate = Completer<void>();
    final refreshing = controller.refreshTrack(await edit('a'));
    await pumpEventQueue();

    player.loadGate = null;
    await controller.stepNext();
    gate.complete();
    await refreshing;

    expect(controller.currentTrack!.id, 'b');
    expect(player.loadedFiles.last, '/music/b.mp3');
    // Uma chamada por faixa; a reabertura que ficou para trás não toca nada.
    expect(player.playCalls, 2);
    expect(player.speeds, hasLength(2));
  });

  test('falha ao reabrir aparece como erro de reprodução', () async {
    await controller.playTracks(library.items, startTrackId: 'a');
    player.failsOnLoad = true;

    await controller.refreshTrack(await edit('a'));

    expect(controller.errorMessage, 'arquivo ausente');
  });
}
