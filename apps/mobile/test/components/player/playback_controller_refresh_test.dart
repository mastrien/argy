import 'dart:async';

import 'package:argy/components/player/playback_controller.dart';
import 'package:argy/domain/media/media_category.dart';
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

  // Podcasts: o `saveGate` segura a gravação da posição, que é o que prolonga
  // a troca de faixa e deixa a edição chegar no meio dela.
  test('editar durante a troca de faixa não cancela a troca', () async {
    final podcasts = InMemoryMediaLibrary([
      sampleMediaItem('p1', category: MediaCategory.podcast),
      sampleMediaItem('p2', category: MediaCategory.podcast),
    ]);
    final other = FakeAudioPlayer();
    final podcastPlayer = PlaybackController(
      player: other,
      saver: PlaybackPositionSaver(podcasts),
    );
    addTearDown(() async {
      podcastPlayer.dispose();
      await other.dispose();
    });
    await podcastPlayer.playTracks(podcasts.items);
    final edited = await podcasts.updateMediaMetadata(
      'p1',
      title: 'N',
      author: 'C',
    );
    podcasts.saveGate = Completer<void>();

    final stepping = podcastPlayer.stepNext();
    await pumpEventQueue();
    final refreshing = podcastPlayer.refreshTrack(edited);
    podcasts.saveGate!.complete();
    await Future.wait([stepping, refreshing]);

    expect(podcastPlayer.currentTrack!.id, 'p2');
    expect(other.loadedFiles, ['/music/p1.mp3', '/music/p2.mp3']);
    expect(other.playing, isTrue);
  });

  test(
    'edição durante a carga da faixa seguinte reabre ao fim da troca',
    () async {
      await controller.playTracks(library.items, startTrackId: 'a');
      final gate = player.loadGate = Completer<void>();
      final stepping = controller.stepNext();
      await pumpEventQueue();
      expect(controller.currentTrack!.id, 'b');
      final refreshing = controller.refreshTrack(await edit('b'));
      await refreshing;
      expect(player.loadedFiles, ['/music/a.mp3', '/music/b.mp3']);

      player.loadGate = null;
      gate.complete();
      await stepping;

      // O arquivo mudou depois de a carga começar: precisa ser aberto de novo.
      expect(player.loadedFiles, [
        '/music/a.mp3',
        '/music/b.mp3',
        '/music/b.mp3',
      ]);
      expect(controller.currentTrack!.title, 'Novo b');
      expect(player.playing, isTrue);
    },
  );

  test('edição no fim da última faixa reabre depois do avanço', () async {
    final podcasts = InMemoryMediaLibrary([
      sampleMediaItem('p1', category: MediaCategory.podcast),
    ]);
    final other = FakeAudioPlayer();
    final podcastPlayer = PlaybackController(
      player: other,
      saver: PlaybackPositionSaver(podcasts),
    );
    addTearDown(() async {
      podcastPlayer.dispose();
      await other.dispose();
    });
    await podcastPlayer.playTracks(podcasts.items);
    final edited = await podcasts.updateMediaMetadata(
      'p1',
      title: 'N',
      author: 'C',
    );
    podcasts.saveGate = Completer<void>();

    other.emitCompleted();
    await pumpEventQueue();
    final refreshing = podcastPlayer.refreshTrack(edited);
    podcasts.saveGate!.complete();
    await refreshing;
    await pumpEventQueue();

    expect(other.loadedFiles, ['/music/p1.mp3', '/music/p1.mp3']);
  });

  test(
    'a edição adiada de uma faixa que ficou para trás é descartada',
    () async {
      final podcasts = InMemoryMediaLibrary([
        sampleMediaItem('p1', category: MediaCategory.podcast),
        sampleMediaItem('p2', category: MediaCategory.podcast),
      ]);
      final other = FakeAudioPlayer();
      final podcastPlayer = PlaybackController(
        player: other,
        saver: PlaybackPositionSaver(podcasts),
      );
      addTearDown(() async {
        podcastPlayer.dispose();
        await other.dispose();
      });
      await podcastPlayer.playTracks(podcasts.items);
      final edited = await podcasts.updateMediaMetadata(
        'p1',
        title: 'N',
        author: 'C',
      );
      podcasts.saveGate = Completer<void>();
      final stepping = podcastPlayer.stepNext();
      await pumpEventQueue();
      final refreshing = podcastPlayer.refreshTrack(edited);
      podcasts.saveGate!.complete();
      await Future.wait([stepping, refreshing]);

      // Uma edição antiga não pode reabrir a faixa que veio depois.
      await podcastPlayer.stepPrevious();
      expect(other.loadedFiles, [
        '/music/p1.mp3',
        '/music/p2.mp3',
        '/music/p1.mp3',
      ]);
    },
  );

  test(
    'depois da troca, editar a faixa atual volta a reabrir o arquivo',
    () async {
      await controller.playTracks(library.items, startTrackId: 'a');
      await controller.stepNext();
      expect(player.loadedFiles, hasLength(2));

      await controller.refreshTrack(await edit('b'));

      expect(player.loadedFiles, hasLength(3));
      expect(player.loadedFiles.last, '/music/b.mp3');
    },
  );

  test('editar no fim de um podcast não cancela o avanço', () async {
    final podcasts = InMemoryMediaLibrary([
      sampleMediaItem('p1', category: MediaCategory.podcast),
      sampleMediaItem('p2', category: MediaCategory.podcast),
    ]);
    final other = FakeAudioPlayer();
    final podcastPlayer = PlaybackController(
      player: other,
      saver: PlaybackPositionSaver(podcasts),
    );
    addTearDown(() async {
      podcastPlayer.dispose();
      await other.dispose();
    });
    await podcastPlayer.playTracks(podcasts.items);
    podcasts.saveGate = Completer<void>();

    other.emitCompleted();
    await pumpEventQueue();
    final refreshing = podcastPlayer.refreshTrack(
      await podcasts.updateMediaMetadata('p1', title: 'N', author: 'C'),
    );
    podcasts.saveGate!.complete();
    await refreshing;
    await pumpEventQueue();

    expect(podcastPlayer.currentTrack!.id, 'p2');
  });

  test('pausar enquanto a faixa reabre não faz o áudio voltar', () async {
    await controller.playTracks(library.items, startTrackId: 'a');
    final gate = player.loadGate = Completer<void>();
    final refreshing = controller.refreshTrack(await edit('a'));
    await pumpEventQueue();

    player.loadGate = null;
    await controller.togglePlay();
    gate.complete();
    await refreshing;

    expect(controller.isPlaying, isFalse);
    expect(player.playing, isFalse);
  });

  test('a posição não muda por eventos durante a recarga', () async {
    await controller.playTracks(library.items, startTrackId: 'a');
    player.emitPosition(42);
    await pumpEventQueue();
    final gate = player.loadGate = Completer<void>();
    final refreshing = controller.refreshTrack(await edit('a'));
    await pumpEventQueue();

    player.emitPosition(0);
    await pumpEventQueue();
    expect(controller.positionSeconds, 42);
    gate.complete();
    await refreshing;
  });

  test('a velocidade do podcast é reaplicada ao reabrir', () async {
    final podcasts = InMemoryMediaLibrary([
      sampleMediaItem('p1', category: MediaCategory.podcast),
    ]);
    final other = FakeAudioPlayer();
    final podcastPlayer = PlaybackController(
      player: other,
      saver: PlaybackPositionSaver(podcasts),
    );
    addTearDown(() async {
      podcastPlayer.dispose();
      await other.dispose();
    });
    await podcastPlayer.playTracks(podcasts.items);
    await podcastPlayer.setPodcastRate(1.5);
    final speedsBefore = other.speeds.length;

    await podcastPlayer.refreshTrack(
      await podcasts.updateMediaMetadata('p1', title: 'N', author: 'C'),
    );

    expect(other.speeds.length, speedsBefore + 1);
    expect(other.speeds.last, 1.5);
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
