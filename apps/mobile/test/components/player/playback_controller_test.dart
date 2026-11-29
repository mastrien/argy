import 'package:argy/components/player/playback_controller.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:argy/domain/playback/playback_queue_engine.dart';
import 'package:argy/services/playback_position_saver.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_audio_player.dart';
import '../../support/in_memory_library_ports.dart';

MediaItem _podcast(String id, {int duration = 3000, int position = 0}) {
  final base = sampleMediaItem(
    id,
    durationSeconds: duration,
    category: MediaCategory.podcast,
  );
  return MediaItem(
    id: base.id,
    title: base.title,
    author: base.author,
    sourceUrl: base.sourceUrl,
    sourceProvider: base.sourceProvider,
    durationSeconds: duration,
    category: MediaCategory.podcast,
    isCategoryManual: false,
    audioFormat: base.audioFormat,
    bitrateKbps: base.bitrateKbps,
    filePath: base.filePath,
    lastPositionSeconds: position,
    createdAtEpochMs: 1,
  );
}

class _Rig {
  _Rig(List<MediaItem> items) : library = InMemoryMediaLibrary(items) {
    controller = PlaybackController(
      player: player,
      saver: PlaybackPositionSaver(library),
      random: () => 0.5,
    );
  }

  final InMemoryMediaLibrary library;
  final FakeAudioPlayer player = FakeAudioPlayer();
  late final PlaybackController controller;

  Future<void> settle() => pumpEventQueue();
}

void main() {
  late _Rig rig;

  tearDown(() async {
    rig.controller.dispose();
    await rig.player.dispose();
  });

  group('começar a tocar', () {
    test(
      'música começa do zero em 1x, mesmo com velocidade de podcast escolhida',
      () async {
        rig = _Rig([sampleMediaItem('m1'), sampleMediaItem('m2')]);
        await rig.controller.setPodcastRate(2);

        await rig.controller.playTracks(rig.library.items, startTrackId: 'm2');
        await rig.settle();

        expect(rig.player.loadedFiles, ['/music/m2.mp3']);
        expect(rig.player.startPositions.single, Duration.zero);
        expect(rig.player.speeds.last, 1);
        expect(rig.controller.isPlaying, isTrue);
        expect(rig.controller.currentTrack!.id, 'm2');
      },
    );

    test('podcast retoma de onde parou e reaplica a velocidade', () async {
      rig = _Rig([_podcast('p1', position: 745)]);
      await rig.controller.setPodcastRate(1.5);

      await rig.controller.playTracks(rig.library.items);

      expect(rig.player.startPositions.single, const Duration(seconds: 745));
      expect(rig.player.speeds.last, 1.5);
    });

    test('podcast concluído reinicia do zero', () async {
      rig = _Rig([_podcast('p1', position: 3000)]);

      await rig.controller.playTracks(rig.library.items);

      expect(rig.player.startPositions.single, Duration.zero);
    });

    test('falha ao carregar vira mensagem e não toca', () async {
      rig = _Rig([sampleMediaItem('m1')]);
      rig.player.failsOnLoad = true;

      await rig.controller.playTracks(rig.library.items);

      expect(rig.controller.errorMessage, 'arquivo ausente');
      expect(rig.controller.isPlaying, isFalse);
    });
  });

  group('persistência da posição (podcast)', () {
    test('grava a cada 5 s tocando, não antes', () async {
      rig = _Rig([_podcast('p1')]);
      await rig.controller.playTracks(rig.library.items);

      for (final second in [1, 2, 3, 4]) {
        rig.player.emitPosition(second);
        await rig.settle();
      }
      expect(rig.library.savedPositions, isEmpty);
      rig.player.emitPosition(5);
      await rig.settle();
      expect(rig.library.savedPositions, [('p1', 5)]);
      rig.player.emitPosition(9);
      await rig.settle();
      expect(rig.library.savedPositions, [('p1', 5)]);
      rig.player.emitPosition(10);
      await rig.settle();
      expect(rig.library.savedPositions.last, ('p1', 10));
    });

    test('pausar grava na hora', () async {
      rig = _Rig([_podcast('p1')]);
      await rig.controller.playTracks(rig.library.items);
      rig.player.emitPosition(3);
      await rig.settle();

      await rig.controller.togglePlay();

      expect(rig.library.savedPositions.last, ('p1', 3));
      expect(rig.controller.isPlaying, isFalse);
    });

    test('seek e salto gravam na hora, com clamp', () async {
      rig = _Rig([_podcast('p1', duration: 100)]);
      await rig.controller.playTracks(rig.library.items);
      rig.player.emitPosition(80);
      await rig.settle();

      await rig.controller.skipBy(30);
      expect(rig.library.savedPositions.last, ('p1', 100));
      expect(rig.player.seeks.last, const Duration(seconds: 100));

      await rig.controller.skipBy(-30);
      expect(rig.library.savedPositions.last, ('p1', 70));
      await rig.controller.seekTo(-50);
      expect(rig.library.savedPositions.last, ('p1', 0));
    });

    test('trocar de faixa grava a posição da anterior', () async {
      rig = _Rig([_podcast('p1'), _podcast('p2')]);
      await rig.controller.playTracks(rig.library.items);
      rig.player.emitPosition(42);
      await rig.settle();

      await rig.controller.stepNext();

      expect(rig.library.savedPositions.last, ('p1', 42));
      expect(rig.controller.currentTrack!.id, 'p2');
    });

    test('música nunca grava posição', () async {
      rig = _Rig([sampleMediaItem('m1')]);
      await rig.controller.playTracks(rig.library.items);
      rig.player.emitPosition(30);
      await rig.settle();
      await rig.controller.togglePlay();

      expect(rig.library.savedPositions, isEmpty);
    });

    test('falha ao gravar não interrompe a reprodução', () async {
      rig = _Rig([_podcast('p1')]);
      await rig.controller.playTracks(rig.library.items);
      rig.library.failsOnWrite = true;

      rig.player.emitPosition(7);
      await rig.settle();

      expect(rig.controller.isPlaying, isTrue);
      expect(rig.controller.positionSeconds, 7);
    });

    test(
      'ao terminar o episódio grava a duração (próxima abertura reinicia)',
      () async {
        rig = _Rig([_podcast('p1', duration: 600)]);
        await rig.controller.playTracks(rig.library.items);

        rig.player.emitCompleted();
        await rig.settle();

        expect(rig.library.savedPositions.last, ('p1', 600));
        expect(rig.controller.isPlaying, isFalse);
      },
    );
  });

  group('fila e navegação', () {
    test('ao terminar uma faixa avança para a próxima', () async {
      rig = _Rig([sampleMediaItem('m1'), sampleMediaItem('m2')]);
      await rig.controller.playTracks(rig.library.items);

      rig.player.emitCompleted();
      await rig.settle();

      expect(rig.controller.currentTrack!.id, 'm2');
      expect(rig.player.loadedFiles, ['/music/m1.mp3', '/music/m2.mp3']);
      expect(rig.controller.isPlaying, isTrue);
    });

    test('na última faixa o fim para sem avançar', () async {
      rig = _Rig([sampleMediaItem('m1')]);
      await rig.controller.playTracks(rig.library.items);

      rig.player.emitCompleted();
      await rig.settle();

      expect(rig.controller.currentTrack!.id, 'm1');
      expect(rig.controller.isPlaying, isFalse);
    });

    test('anterior e próximo respeitam as pontas', () async {
      rig = _Rig([sampleMediaItem('m1'), sampleMediaItem('m2')]);
      await rig.controller.playTracks(rig.library.items);

      await rig.controller.stepPrevious();
      expect(rig.controller.currentTrack!.id, 'm1');
      await rig.controller.stepNext();
      await rig.controller.stepNext();
      expect(rig.controller.currentTrack!.id, 'm2');
      expect(rig.player.loadedFiles, hasLength(2));
    });

    test(
      'aleatório mantém a faixa atual e a preferência vale para a próxima fila',
      () async {
        rig = _Rig([for (var i = 0; i < 5; i++) sampleMediaItem('m$i')]);
        await rig.controller.playTracks(rig.library.items, startTrackId: 'm3');

        await rig.controller.setShuffle(true);
        expect(rig.controller.currentTrack!.id, 'm3');
        expect(rig.controller.queue.activeOrderPosition, 0);

        await rig.controller.playTracks(rig.library.items, startTrackId: 'm1');
        expect(rig.controller.queue.shuffleEnabled, isTrue);
        expect(rig.controller.currentTrack!.id, 'm1');
        expect(rig.controller.queue.activeOrderPosition, 0);
      },
    );

    test('enfileirar em fila vazia toca; depois só entra na fila', () async {
      rig = _Rig([sampleMediaItem('m1'), sampleMediaItem('m2')]);

      await rig.controller.enqueue(rig.library.items[0], QueuePlacement.end);
      await rig.controller.enqueue(rig.library.items[1], QueuePlacement.next);

      expect(rig.player.loadedFiles, ['/music/m1.mp3']);
      expect(rig.controller.queue.orderedTracks.map((t) => t.id), ['m1', 'm2']);
    });

    test(
      'remover a faixa tocando carrega a seguinte; remover a única para tudo',
      () async {
        rig = _Rig([sampleMediaItem('m1'), sampleMediaItem('m2')]);
        await rig.controller.playTracks(rig.library.items);

        await rig.controller.removeFromQueue(rig.library.items[0]);
        expect(rig.controller.currentTrack!.id, 'm2');
        await rig.controller.removeFromQueue(rig.library.items[1]);
        expect(rig.controller.currentTrack, isNull);
        expect(rig.controller.isPlaying, isFalse);
      },
    );

    test('escolher na fila toca aquela faixa', () async {
      rig = _Rig([for (var i = 0; i < 3; i++) sampleMediaItem('m$i')]);
      await rig.controller.playTracks(rig.library.items);

      await rig.controller.selectFromQueue(rig.library.items[2]);

      expect(rig.controller.currentTrack!.id, 'm2');
    });
  });

  group('velocidade', () {
    test(
      'troca a velocidade do podcast em curso; rejeita valor inválido',
      () async {
        rig = _Rig([_podcast('p1')]);
        await rig.controller.playTracks(rig.library.items);

        await rig.controller.setPodcastRate(1.75);
        expect(rig.player.speeds.last, 1.75);
        expect(rig.controller.currentRate, 1.75);

        await rig.controller.setPodcastRate(3);
        expect(rig.controller.errorMessage, 'Velocidade não suportada.');
        expect(rig.controller.podcastRate, 1.75);
      },
    );

    test('música ignora a velocidade escolhida', () async {
      rig = _Rig([sampleMediaItem('m1')]);
      await rig.controller.playTracks(rig.library.items);

      await rig.controller.setPodcastRate(2);

      expect(rig.player.speeds.last, 1);
      expect(rig.controller.currentRate, 1);
    });
  });
}
