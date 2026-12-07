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
  late List<bool> notifiedPlayingStates;

  setUp(() {
    library = InMemoryMediaLibrary([
      sampleMediaItem('m1', title: 'Track 1'),
      sampleMediaItem('m2', title: 'Track 2'),
    ]);
    player = FakeAudioPlayer();
    controller = PlaybackController(
      player: player,
      saver: PlaybackPositionSaver(library),
      random: () => 0.5,
    );
    notifiedPlayingStates = [];
    controller.addListener(
      () => notifiedPlayingStates.add(controller.isPlaying),
    );
  });

  tearDown(() async {
    controller.dispose();
    await player.dispose();
  });

  test(
    'fim da ultima faixa pausa o player e proxima musica continua pausavel com stream distinct',
    () async {
      player.distinctPlayingStream = true;
      await controller.playTracks([library.items[0]]);
      expect((controller.isPlaying, player.playing), (true, true));

      player.emitCompleted();
      await pumpEventQueue();
      expect((controller.isPlaying, player.playing), (false, false));

      await controller.playTracks([library.items[1]]);
      expect((controller.isPlaying, player.playing), (true, true));

      await controller.togglePlay();
      expect((controller.isPlaying, player.playing), (false, false));
    },
  );

  test(
    'togglePlay pausa corretamente quando evento de playing=true foi perdido',
    () async {
      await controller.playTracks([library.items[0]]);
      await controller.togglePlay();
      expect((controller.isPlaying, player.playing), (false, false));

      player.setPlayingSilently(true);

      await controller.togglePlay();
      expect((controller.isPlaying, player.playing), (false, false));
    },
  );

  test(
    'positionStream reconcilia isPlaying se interface estava travada em falso',
    () async {
      await controller.playTracks([library.items[0]]);
      await controller.togglePlay();
      expect(controller.isPlaying, isFalse);

      notifiedPlayingStates.clear();
      player.setPlayingSilently(true);
      player.emitPosition(12);
      await pumpEventQueue();

      expect(controller.isPlaying, isTrue);
      expect(notifiedPlayingStates, contains(true));
    },
  );

  test(
    'remover unica faixa tocando pausa o player subjacente sem travar proxima faixa',
    () async {
      player.distinctPlayingStream = true;
      await controller.playTracks([library.items[0]]);

      await controller.removeFromQueue(library.items[0]);
      await pumpEventQueue();
      expect(
        (controller.currentTrack, controller.isPlaying, player.playing),
        (null, false, false),
      );

      await controller.playTracks([library.items[1]]);
      expect((controller.isPlaying, player.playing), (true, true));
    },
  );

  test(
    'falha em load suplantado por troca rapida nao grava erro na faixa vencedora',
    () async {
      final slowPodcast = MediaItem(
        id: 'p1',
        title: 'Podcast 1',
        author: 'Autor',
        sourceUrl: 'https://example.com/p1',
        sourceProvider: library.items[0].sourceProvider,
        durationSeconds: 3000,
        category: MediaCategory.podcast,
        isCategoryManual: false,
        audioFormat: library.items[0].audioFormat,
        bitrateKbps: 320,
        filePath: '/pod/p1.mp3',
        lastPositionSeconds: 0,
        createdAtEpochMs: 1,
      );
      await library.insertMediaItem(
        NewMediaItemRecord(
          id: 'p2',
          title: 'Podcast 2',
          author: 'Autor',
          sourceUrl: 'https://example.com/p2',
          sourceProvider: slowPodcast.sourceProvider,
          durationSeconds: 3000,
          audioFormat: slowPodcast.audioFormat,
          bitrateKbps: 320,
          filePath: '/pod/p2.mp3',
          createdAtEpochMs: 2,
        ),
      );

      final gate = Completer<void>();
      player.loadGate = gate;
      final first = controller.playTracks([slowPodcast, library.items.last]);
      await pumpEventQueue();

      player.loadGate = null;
      await controller.playTracks([library.items[1]]);

      player.failsOnLoad = true;
      gate.complete();
      await first;

      expect(controller.currentTrack!.id, 'm2');
      expect(controller.errorMessage, isNull);
      expect(controller.isPlaying, isTrue);
    },
  );
}
