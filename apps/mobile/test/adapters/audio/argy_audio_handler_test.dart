import 'package:argy/adapters/audio/argy_audio_handler.dart';
import 'package:argy/components/player/playback_controller.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_item.dart' as argy;
import 'package:argy/services/playback_position_saver.dart';
import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_audio_player.dart';
import '../../support/in_memory_library_ports.dart';

argy.MediaItem _podcast(String id) {
  final base = sampleMediaItem(
    id,
    durationSeconds: 3000,
    category: MediaCategory.podcast,
  );
  return argy.MediaItem(
    id: id,
    title: 'Episódio $id',
    author: 'Apresentadora',
    sourceUrl: base.sourceUrl,
    sourceProvider: base.sourceProvider,
    durationSeconds: 3000,
    category: MediaCategory.podcast,
    isCategoryManual: false,
    audioFormat: base.audioFormat,
    bitrateKbps: base.bitrateKbps,
    filePath: '/pod/$id.mp3',
    coverArtPath: '/covers/$id.jpg',
    lastPositionSeconds: 0,
    createdAtEpochMs: 1,
  );
}

void main() {
  late InMemoryMediaLibrary library;
  late FakeAudioPlayer player;
  late PlaybackController controller;
  late ArgyAudioHandler handler;

  setUp(() {
    library = InMemoryMediaLibrary([
      _podcast('p1'),
      _podcast('p2'),
      _podcast('p3'),
    ]);
    player = FakeAudioPlayer();
    controller = PlaybackController(
      player: player,
      saver: PlaybackPositionSaver(library),
    );
    handler = ArgyAudioHandler(controller);
  });

  tearDown(() async {
    handler.dispose();
    controller.dispose();
    await player.dispose();
  });

  test('editar a faixa atualiza a notificação e a fila da sessão', () async {
    await controller.playTracks(library.items, startTrackId: 'p2');
    await pumpEventQueue();

    await controller.refreshTrack(
      await library.updateMediaMetadata('p2', title: 'Novo', author: 'Col'),
    );
    await pumpEventQueue();

    expect(handler.mediaItem.value!.title, 'Novo');
    expect(handler.mediaItem.value!.artist, 'Col');
    expect(handler.queue.value[1].title, 'Novo');

    // Faixa fora da música atual: só a fila muda.
    await controller.refreshTrack(
      await library.updateMediaMetadata(
        'p3',
        title: 'Episódio p3',
        author: 'Só o autor',
      ),
    );
    await pumpEventQueue();
    expect(handler.queue.value[2].artist, 'Só o autor');
    expect(handler.mediaItem.value!.id, 'p2');
  });

  test('sem faixa: sessão vazia', () {
    expect(handler.mediaItem.value, isNull);
    expect(handler.queue.value, isEmpty);
    expect(handler.playbackState.value.playing, isFalse);
  });

  test(
    'ao tocar publica faixa, fila e estado com os cinco controles',
    () async {
      await controller.playTracks(library.items, startTrackId: 'p2');
      await pumpEventQueue();

      final item = handler.mediaItem.value!;
      expect(item.id, 'p2');
      expect(item.title, 'Episódio p2');
      expect(item.artist, 'Apresentadora');
      expect(item.duration, const Duration(seconds: 3000));
      expect(item.artUri, Uri.file('/covers/p2.jpg'));
      expect(handler.queue.value.map((i) => i.id), ['p1', 'p2', 'p3']);
      final state = handler.playbackState.value;
      expect(state.playing, isTrue);
      expect(state.queueIndex, 1);
      expect(state.processingState, AudioProcessingState.ready);
      expect(state.systemActions, {MediaAction.seek});
      expect(state.controls, [
        MediaControl.skipToPrevious,
        MediaControl.rewind,
        MediaControl.pause,
        MediaControl.fastForward,
        MediaControl.skipToNext,
      ]);
      expect(state.androidCompactActionIndices, [0, 2, 4]);
    },
  );

  test(
    'pausar troca o controle e a velocidade do podcast vai para a sessão',
    () async {
      await controller.playTracks(library.items);
      await controller.setPodcastRate(1.5);

      await handler.pause();
      await pumpEventQueue();

      final state = handler.playbackState.value;
      expect(state.playing, isFalse);
      expect(state.controls[2], MediaControl.play);
      expect(state.speed, 1.5);
    },
  );

  test('a posição publicada acompanha o player', () async {
    await controller.playTracks(library.items);

    player.emitPosition(42);
    await pumpEventQueue();

    expect(
      handler.playbackState.value.updatePosition,
      const Duration(seconds: 42),
    );
  });

  test('o item de mídia só é republicado quando a faixa muda', () async {
    await controller.playTracks(library.items);
    final first = handler.mediaItem.value;
    final firstQueue = handler.queue.value;

    player.emitPosition(10);
    await pumpEventQueue();
    expect(identical(handler.mediaItem.value, first), isTrue);
    expect(identical(handler.queue.value, firstQueue), isTrue);

    await handler.skipToNext();
    await pumpEventQueue();
    expect(handler.mediaItem.value!.id, 'p2');
  });

  test('play, pause, próxima, anterior e seek chamam o controller', () async {
    await controller.playTracks(library.items, startTrackId: 'p2');

    await handler.pause();
    expect(controller.isPlaying, isFalse);
    await handler.pause();
    expect(controller.isPlaying, isFalse);
    await handler.play();
    expect(controller.isPlaying, isTrue);
    await handler.play();
    expect(controller.isPlaying, isTrue);

    await handler.skipToNext();
    expect(controller.currentTrack!.id, 'p3');
    await handler.skipToPrevious();
    expect(controller.currentTrack!.id, 'p2');
    await handler.seek(const Duration(seconds: 90));
    expect(player.seeks.last, const Duration(seconds: 90));
  });

  test('stop pausa sem esvaziar a fila', () async {
    await controller.playTracks(library.items);

    await handler.stop();

    expect(controller.isPlaying, isFalse);
    expect(controller.currentTrack, isNotNull);
  });

  test('voltar 15 s e avançar 30 s', () async {
    await controller.playTracks(library.items);
    player.emitPosition(100);
    await pumpEventQueue();

    await handler.fastForward();
    expect(player.seeks.last, const Duration(seconds: 130));
    await handler.rewind();
    expect(player.seeks.last, const Duration(seconds: 115));
  });

  test(
    'ação personalizada "skip" faz os quatro saltos e ignora o resto',
    () async {
      await controller.playTracks(library.items);
      player.emitPosition(100);
      await pumpEventQueue();

      await handler.customAction('skip', {'seconds': 15});
      expect(player.seeks.last, const Duration(seconds: 115));
      await handler.customAction('skip', {'seconds': -30});
      expect(player.seeks.last, const Duration(seconds: 85));
      final seeksBefore = player.seeks.length;
      await handler.customAction('skip', {'seconds': 'x'});
      await handler.customAction('outra', {'seconds': 15});
      expect(player.seeks, hasLength(seeksBefore));
    },
  );

  test(
    'skipToQueueItem escolhe pelo índice e ignora índice inválido',
    () async {
      await controller.playTracks(library.items);

      await handler.skipToQueueItem(2);
      expect(controller.currentTrack!.id, 'p3');
      await handler.skipToQueueItem(9);
      await handler.skipToQueueItem(-1);
      expect(controller.currentTrack!.id, 'p3');
    },
  );

  test('erro de reprodução vai para o estado de erro da sessão', () async {
    player.failsOnLoad = true;

    await controller.playTracks(library.items);
    await pumpEventQueue();

    final state = handler.playbackState.value;
    expect(state.processingState, AudioProcessingState.error);
    expect(state.errorMessage, 'arquivo ausente');
  });

  test('capa remota vira artUri http; sem capa fica nulo', () async {
    final remote = argy.MediaItem(
      id: 'r',
      title: 'Remota',
      author: 'A',
      sourceUrl: 'https://x/r',
      sourceProvider: library.items.first.sourceProvider,
      durationSeconds: 100,
      category: MediaCategory.music,
      isCategoryManual: false,
      audioFormat: library.items.first.audioFormat,
      bitrateKbps: 320,
      filePath: '/m/r.mp3',
      coverArtPath: 'https://img.example/capa.jpg',
      lastPositionSeconds: 0,
      createdAtEpochMs: 1,
    );
    await controller.playTracks([remote, sampleMediaItem('m2')]);
    expect(
      handler.mediaItem.value!.artUri,
      Uri.parse('https://img.example/capa.jpg'),
    );

    await handler.skipToNext();
    await pumpEventQueue();
    expect(handler.mediaItem.value!.artUri, isNull);
  });

  test('esvaziar a fila limpa a sessão', () async {
    await controller.playTracks([library.items.first]);
    await controller.removeFromQueue(library.items.first);
    await pumpEventQueue();

    expect(handler.mediaItem.value, isNull);
    expect(handler.queue.value, isEmpty);
  });
}
