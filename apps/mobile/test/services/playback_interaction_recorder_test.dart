import 'package:argy/components/player/playback_controller.dart';
import 'package:argy/domain/playback/playback_interaction_event.dart';
import 'package:argy/domain/playback/playback_queue_engine.dart';
import 'package:argy/services/playback_interaction_recorder.dart';
import 'package:argy/services/playback_position_saver.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_audio_player.dart';
import '../support/in_memory_library_ports.dart';
import '../support/in_memory_playback_interactions.dart';

void main() {
  late InMemoryMediaLibrary library;
  late FakeAudioPlayer player;
  late InMemoryPlaybackInteractions store;
  late PlaybackInteractionRecorder recorder;
  late PlaybackController controller;
  late DateTime now;

  setUp(() {
    now = DateTime(2026, 12, 3, 21, 15);
    library = InMemoryMediaLibrary([
      sampleMediaItem('m1', title: 'Track 1', durationSeconds: 200),
      sampleMediaItem('m2', title: 'Track 2', durationSeconds: 200),
      sampleMediaItem('m3', title: 'Track 3', durationSeconds: 200),
    ]);
    player = FakeAudioPlayer();
    store = InMemoryPlaybackInteractions();
    recorder = PlaybackInteractionRecorder(store, clock: () => now);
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

  Future<void> tickListen(Duration elapsed, int positionSeconds) async {
    now = now.add(elapsed);
    player.emitPosition(positionSeconds);
    await pumpEventQueue();
  }

  test('registra inicio manual com horario, shuffle e playlist', () async {
    await controller.setShuffle(true);
    await controller.playTracks(
      library.items,
      startTrackId: 'm1',
      playlistId: 'pl-1',
      playlistName: 'Treino',
    );
    await recorder.pendingWrites;

    final event = store.events.single;
    expect(event.eventType, PlaybackInteractionType.userStarted);
    expect(event.mediaId, 'm1');
    expect(event.localHour, 21);
    expect(event.localWeekday, DateTime.thursday);
    expect(event.shuffleEnabled, isTrue);
    expect((event.playlistId, event.playlistName), ('pl-1', 'Treino'));
  });

  test(
    'registra tocar em seguida e adicionar a fila sem quebrar sessao',
    () async {
      await controller.playTracks([library.items[0]]);
      await tickListen(const Duration(seconds: 3), 3);

      await controller.enqueue(library.items[1], QueuePlacement.next);
      await controller.enqueue(library.items[2], QueuePlacement.end);
      await tickListen(const Duration(seconds: 2), 20);
      await controller.stepNext();
      await recorder.pendingWrites;

      expect(store.events.map((e) => e.eventType), [
        PlaybackInteractionType.userStarted,
        PlaybackInteractionType.queuedPlayNext,
        PlaybackInteractionType.queuedEnd,
        PlaybackInteractionType.skippedNext,
      ]);
      expect(store.events[1].mediaId, 'm2');
      expect(store.events[2].mediaId, 'm3');
      // O tempo ouvido da faixa atual continuou acumulando (3s + 2s = 5000 ms).
      expect(store.events.last.listenedMs, 5000);
    },
  );

  test('diferencia skip nos primeiros 10% do skip aos 98%', () async {
    await controller.playTracks([library.items[0], library.items[1]]);
    await tickListen(const Duration(seconds: 2), 20);
    now = now.add(const Duration(seconds: 1));
    await controller.stepNext();

    await controller.playTracks([library.items[2], library.items[1]]);
    await tickListen(const Duration(seconds: 3), 196);
    await controller.stepNext();
    await recorder.pendingWrites;

    final skips = store.events
        .where((e) => e.eventType == PlaybackInteractionType.skippedNext)
        .toList();
    expect(skips, hasLength(2));
    expect((skips[0].positionSeconds, skips[0].listenedMs), (20, 3000));
    expect(skips[0].completionRatio, closeTo(0.10, 0.0001));
    expect(skips[0].previousMediaId, isNull);
    expect((skips[1].positionSeconds, skips[1].listenedMs), (196, 3000));
    expect(skips[1].completionRatio, closeTo(0.98, 0.0001));
    expect(skips[1].previousMediaId, 'm2');
  });

  test('conclusao natural nao gera skip e registra autoAdvanced', () async {
    await controller.playTracks([library.items[0], library.items[1]]);
    await tickListen(const Duration(seconds: 4), 199);

    player.emitCompleted();
    await pumpEventQueue();
    await tickListen(const Duration(seconds: 2), 199);
    player.emitCompleted();
    await pumpEventQueue();
    await recorder.pendingWrites;

    expect(store.events.map((e) => (e.eventType, e.mediaId)), [
      (PlaybackInteractionType.userStarted, 'm1'),
      (PlaybackInteractionType.completed, 'm1'),
      (PlaybackInteractionType.autoAdvanced, 'm2'),
      (PlaybackInteractionType.completed, 'm2'),
    ]);
    expect(store.events[1].completionRatio, 1);
    expect(store.events[1].listenedMs, 4000);
    expect(store.events[1].previousMediaId, isNull);
    expect(store.events[2].previousMediaId, 'm1');
    expect(store.events[3].previousMediaId, 'm1');
  });

  test(
    'trocar ou voltar apos conclusao da ultima faixa nao gera abandono',
    () async {
      await controller.playTracks([library.items[0], library.items[1]]);
      await controller.stepNext();
      await tickListen(const Duration(seconds: 3), 199);
      player.emitCompleted();
      await pumpEventQueue();

      await controller.playTracks([library.items[2], library.items[1]]);
      await controller.stepNext();
      await tickListen(const Duration(seconds: 2), 199);
      player.emitCompleted();
      await pumpEventQueue();
      await controller.stepPrevious();
      await recorder.pendingWrites;

      expect(
        store.events.map((e) => (e.eventType, e.mediaId, e.previousMediaId)),
        [
          (PlaybackInteractionType.userStarted, 'm1', null),
          (PlaybackInteractionType.skippedNext, 'm1', null),
          (PlaybackInteractionType.completed, 'm2', 'm1'),
          (PlaybackInteractionType.userStarted, 'm3', 'm2'),
          (PlaybackInteractionType.skippedNext, 'm3', 'm2'),
          (PlaybackInteractionType.completed, 'm2', 'm3'),
        ],
      );
    },
  );

  test('troca direta, voltar, remover da fila e refreshTrack', () async {
    await controller.playTracks(library.items);
    await tickListen(const Duration(seconds: 2), 15);
    await controller.selectFromQueue(library.items[1]);
    await tickListen(const Duration(seconds: 1), 10);
    await controller.stepPrevious();
    await tickListen(const Duration(seconds: 1), 5);
    await controller.removeFromQueue(library.items[2]);
    await controller.refreshTrack(
      await library.updateMediaMetadata('m1', title: 'Editada', author: 'A'),
    );
    await controller.removeFromQueue(library.items[0]);
    await recorder.pendingWrites;

    expect(
      store.events.map((e) => (e.eventType, e.mediaId, e.previousMediaId)),
      [
        (PlaybackInteractionType.userStarted, 'm1', null),
        (PlaybackInteractionType.switchedTrack, 'm1', null),
        (PlaybackInteractionType.userStarted, 'm2', 'm1'),
        (PlaybackInteractionType.skippedPrevious, 'm2', 'm1'),
        (PlaybackInteractionType.removedFromQueue, 'm3', 'm1'),
        (PlaybackInteractionType.removedFromQueue, 'm1', 'm2'),
      ],
    );
    // Remover m3 (inativa) e reabrir m1 por edição não zeraram nem sujaram m1.
    expect(store.events[4].listenedMs, 0);
    expect(store.events[5].listenedMs, 1000);
  });

  test('falha ao persistir evento nao interrompe a reproducao', () async {
    store.failsOnWrite = true;

    await controller.playTracks([library.items[0], library.items[1]]);
    await controller.stepNext();
    await recorder.pendingWrites;

    expect(controller.currentTrack!.id, 'm2');
    expect(controller.errorMessage, isNull);
    expect(controller.isPlaying, isTrue);
  });
}
