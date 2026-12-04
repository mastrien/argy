import 'package:argy/adapters/audio/argy_audio_handler.dart';
import 'package:argy/components/player/playback_controller.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_playback_padding.dart';
import 'package:argy/domain/playback/playback_interaction_event.dart';
import 'package:argy/services/playback_interaction_recorder.dart';
import 'package:argy/services/playback_position_saver.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_audio_player.dart';
import '../../support/in_memory_library_ports.dart';
import '../../support/in_memory_playback_interactions.dart';

void main() {
  late InMemoryMediaLibrary library;
  late FakeAudioPlayer player;
  late InMemoryPlaybackInteractions store;
  late PlaybackInteractionRecorder recorder;
  late PlaybackController controller;

  setUp(() {
    library = InMemoryMediaLibrary([
      sampleMediaItem(
        'm1',
        title: 'Com Padding',
        durationSeconds: 240,
        playbackStartSeconds: 10,
        playbackEndSeconds: 202,
      ),
      sampleMediaItem('m2', title: 'Segunda', durationSeconds: 180),
      sampleMediaItem(
        'p1',
        title: 'Podcast',
        category: MediaCategory.podcast,
        durationSeconds: 300,
        playbackStartSeconds: 15,
        playbackEndSeconds: 250,
      ),
      sampleMediaItem('m3', title: 'Terceira', durationSeconds: 190),
    ]);
    player = FakeAudioPlayer();
    store = InMemoryPlaybackInteractions();
    recorder = PlaybackInteractionRecorder(store);
    controller = PlaybackController(
      player: player,
      saver: PlaybackPositionSaver(library),
      random: () => 0.5,
      interactions: recorder,
    );
    recorder.attach(controller);
  });

  tearDown(() async {
    await recorder.dispose();
    controller.dispose();
    await player.dispose();
  });

  test(
    'inicia no padding inicial e avanca ao atingir o padding final',
    () async {
      await controller.playTracks([
        library.items[0],
        library.items[1],
        library.items[3],
      ]);

      expect(player.startPositions.single, const Duration(seconds: 10));
      expect(controller.positionSeconds, 10);

      // Avanca unicamente pelo padding final; ticks extras nao pulam m2.
      player.emitPosition(202);
      player.emitPosition(203);
      await pumpEventQueue();
      await recorder.pendingWrites;

      expect(controller.currentTrack!.id, 'm2');
      expect(player.loadedFiles, ['/music/m1.mp3', '/music/m2.mp3']);
      final completed = store.events.firstWhere(
        (e) => e.eventType == PlaybackInteractionType.completed,
      );
      expect(completed.positionSeconds, 202);
      expect(completed.completionRatio, 1);
    },
  );

  test(
    'na ultima faixa pausa no fim, ignora ticks extras e retoma no inicio',
    () async {
      await controller.playTracks([library.items[0]]);

      player.emitPosition(202);
      player.emitPosition(205);
      player.emitCompleted();
      await pumpEventQueue();
      await recorder.pendingWrites;

      expect(controller.isPlaying, isFalse);
      expect(player.playing, isFalse);
      expect(controller.positionSeconds, 202);
      expect(
        store.events.where(
          (e) => e.eventType == PlaybackInteractionType.completed,
        ),
        hasLength(1),
      );

      await controller.togglePlay();

      expect(controller.isPlaying, isTrue);
      expect(player.seeks.last, const Duration(seconds: 10));
      expect(controller.positionSeconds, 10);
    },
  );

  test(
    'faixa so com padding inicial retoma nele apos conclusao natural',
    () async {
      final onlyStart = sampleMediaItem(
        's1',
        durationSeconds: 180,
        playbackStartSeconds: 10,
      );
      await controller.playTracks([onlyStart]);

      player.emitPosition(180);
      player.emitCompleted();
      await pumpEventQueue();
      expect(controller.isPlaying, isFalse);

      await controller.togglePlay();

      expect(controller.isPlaying, isTrue);
      expect(player.seeks.last, const Duration(seconds: 10));
      expect(controller.positionSeconds, 10);
    },
  );

  test('seekTo e skipBy respeitam a janela com padding', () async {
    await controller.playTracks([library.items[0]]);

    await controller.seekTo(2);
    expect(player.seeks.last, const Duration(seconds: 10));
    await controller.skipBy(300);
    expect(player.seeks.last, const Duration(seconds: 202));
  });

  test(
    'editar so padding aplica ao vivo sem reabrir arquivo nem vazar posicao',
    () async {
      final handler = ArgyAudioHandler(controller);
      addTearDown(handler.dispose);
      await controller.playTracks([library.items[0]]);
      expect(player.loadedFiles, hasLength(1));

      final withLaterStart = await library.updateMediaMetadata(
        'm1',
        title: 'Com Padding',
        author: 'Autor',
        playbackPadding: const MediaPlaybackPadding(
          startSeconds: 25,
          endSeconds: 202,
        ),
      );
      await controller.refreshTrack(withLaterStart);

      expect(player.loadedFiles, hasLength(1));
      expect(player.seeks.last, const Duration(seconds: 25));

      final withEarlierEnd = await library.updateMediaMetadata(
        'm1',
        title: 'Com Padding',
        author: 'Autor',
        playbackPadding: const MediaPlaybackPadding(
          startSeconds: 10,
          endSeconds: 20,
        ),
      );
      await controller.refreshTrack(withEarlierEnd);
      await pumpEventQueue();

      expect(controller.isPlaying, isFalse);
      expect(player.playing, isFalse);
      expect(controller.positionSeconds, 20);
      expect(
        handler.playbackState.value.updatePosition,
        const Duration(seconds: 20),
      );
      expect(handler.mediaItem.value!.duration, const Duration(seconds: 20));
    },
  );

  test('podcast respeita padding inicial na retomada e reinicio', () async {
    await library.updatePlaybackPosition('p1', 5);
    await controller.playTracks([library.items[2]]);
    expect(player.startPositions.last, const Duration(seconds: 15));

    await library.updatePlaybackPosition('p1', 250);
    await controller.playTracks([library.items[2]]);
    expect(player.startPositions.last, const Duration(seconds: 15));
  });

  test('telemetry calcula proporcao relativa a janela com padding', () async {
    await controller.playTracks([library.items[0], library.items[1]]);
    // Janela efetiva = 10..202 (192 s); posicao 106 = metade exata (0.5).
    player.emitPosition(106);
    await pumpEventQueue();
    await controller.stepNext();
    await recorder.pendingWrites;

    final skip = store.events.firstWhere(
      (e) => e.eventType == PlaybackInteractionType.skippedNext,
    );
    expect(skip.completionRatio, closeTo(0.5, 0.0001));
  });

  test(
    'ArgyAudioHandler republica item e fila quando padding muda ou volta ao padrao',
    () async {
      final handler = ArgyAudioHandler(controller);
      addTearDown(handler.dispose);
      await controller.playTracks([library.items[1]]);
      expect(handler.mediaItem.value!.duration, const Duration(seconds: 180));
      expect(handler.queue.value.single.duration, const Duration(seconds: 180));

      final trimmed = await library.updateMediaMetadata(
        'm2',
        title: 'Segunda',
        author: 'Autor',
        playbackPadding: const MediaPlaybackPadding(
          startSeconds: 5,
          endSeconds: 150,
        ),
      );
      await controller.refreshTrack(trimmed);
      expect(handler.mediaItem.value!.duration, const Duration(seconds: 150));
      expect(handler.queue.value.single.duration, const Duration(seconds: 150));

      final cleared = await library.updateMediaMetadata(
        'm2',
        title: 'Segunda',
        author: 'Autor',
        playbackPadding: const MediaPlaybackPadding(
          startSeconds: 0,
          endSeconds: null,
        ),
      );
      await controller.refreshTrack(cleared);
      expect(handler.mediaItem.value!.duration, const Duration(seconds: 180));
      expect(handler.queue.value.single.duration, const Duration(seconds: 180));
    },
  );
}
