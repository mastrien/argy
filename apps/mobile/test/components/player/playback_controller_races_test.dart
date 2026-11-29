import 'dart:async';

import 'package:argy/components/player/playback_controller.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:argy/services/playback_position_saver.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_audio_player.dart';
import '../../support/in_memory_library_ports.dart';

MediaItem _podcast(String id) {
  final base = sampleMediaItem(
    id,
    durationSeconds: 3000,
    category: MediaCategory.podcast,
  );
  return MediaItem(
    id: id,
    title: 'Episódio $id',
    author: base.author,
    sourceUrl: base.sourceUrl,
    sourceProvider: base.sourceProvider,
    durationSeconds: 3000,
    category: MediaCategory.podcast,
    isCategoryManual: false,
    audioFormat: base.audioFormat,
    bitrateKbps: base.bitrateKbps,
    filePath: '/pod/$id.mp3',
    lastPositionSeconds: 0,
    createdAtEpochMs: 1,
  );
}

void main() {
  late InMemoryMediaLibrary library;
  late FakeAudioPlayer player;
  late PlaybackController controller;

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
  });

  tearDown(() async {
    controller.dispose();
    await player.dispose();
  });

  test('fim da faixa e "próxima" ao mesmo tempo não pulam uma faixa', () async {
    await controller.playTracks(library.items);
    library.saveGate = Completer<void>();

    player.emitCompleted();
    await pumpEventQueue();
    final userNext = controller.stepNext();
    await pumpEventQueue();
    library.saveGate!.complete();
    await userNext;
    await pumpEventQueue();

    expect(controller.currentTrack!.id, 'p2');
    expect(player.loadedFiles, ['/pod/p1.mp3', '/pod/p2.mp3']);
  });

  test(
    'posição da faixa antiga durante o carregamento não é gravada na nova',
    () async {
      await controller.playTracks(library.items);
      player.loadGate = Completer<void>();

      final switching = controller.stepNext();
      await pumpEventQueue();
      player.emitPosition(1001);
      await pumpEventQueue();
      player.loadGate!.complete();
      await switching;

      expect(
        library.savedPositions.where((saved) => saved.$1 == 'p2'),
        isEmpty,
      );
      expect(controller.positionSeconds, 0);
    },
  );

  test(
    'evento de fim atrasado, durante o carregamento, não conclui a faixa nova',
    () async {
      await controller.playTracks(library.items);
      player.loadGate = Completer<void>();

      final switching = controller.stepNext();
      await pumpEventQueue();
      player.emitCompleted();
      await pumpEventQueue();
      player.loadGate!.complete();
      await switching;
      await pumpEventQueue();

      expect(controller.currentTrack!.id, 'p2');
      expect(library.savedPositions, isNot(contains(('p2', 3000))));
      expect(player.loadedFiles, ['/pod/p1.mp3', '/pod/p2.mp3']);
    },
  );

  test('duas trocas seguidas tocam só a última faixa pedida', () async {
    await controller.playTracks(library.items);
    player.loadGate = Completer<void>();

    final first = controller.selectFromQueue(library.items[1]);
    await pumpEventQueue();
    final second = controller.selectFromQueue(library.items[2]);
    await pumpEventQueue();
    player.loadGate!.complete();
    await Future.wait([first, second]);

    expect(controller.currentTrack!.id, 'p3');
    expect(player.playing, isTrue);
    expect(player.playCalls, 2);
  });

  group('grava a posição da faixa anterior ao trocar, mesmo abaixo de 5 s', () {
    test('próxima', () async {
      await controller.playTracks(library.items);
      player.emitPosition(3);
      await pumpEventQueue();

      await controller.stepNext();

      expect(library.savedPositions, contains(('p1', 3)));
    });

    test('anterior', () async {
      await controller.playTracks(library.items, startTrackId: 'p2');
      player.emitPosition(4);
      await pumpEventQueue();

      await controller.stepPrevious();

      expect(library.savedPositions, contains(('p2', 4)));
    });

    test('escolher na fila', () async {
      await controller.playTracks(library.items);
      player.emitPosition(2);
      await pumpEventQueue();

      await controller.selectFromQueue(library.items[2]);

      expect(library.savedPositions, contains(('p1', 2)));
    });
  });

  test('pausado, atualizações de posição não gravam', () async {
    await controller.playTracks(library.items);
    await controller.togglePlay();
    library.savedPositions.clear();

    player.emitPosition(60);
    await pumpEventQueue();

    expect(library.savedPositions, isEmpty);
    expect(controller.positionSeconds, 60);
  });

  test(
    'próxima durante o flush e fim da faixa em seguida avançam só uma vez',
    () async {
      await controller.playTracks(library.items);
      library.saveGate = Completer<void>();

      final userNext = controller.stepNext();
      await pumpEventQueue();
      player.emitCompleted();
      await pumpEventQueue();
      library.saveGate!.complete();
      await userNext;
      await pumpEventQueue();

      expect(controller.currentTrack!.id, 'p2');
      expect(player.loadedFiles, ['/pod/p1.mp3', '/pod/p2.mp3']);
    },
  );

  test(
    'próxima numa fila de uma faixa não invalida o carregamento em curso',
    () async {
      player.loadGate = Completer<void>();

      final loading = controller.playTracks([library.items.first]);
      await pumpEventQueue();
      await controller.stepNext();
      player.loadGate!.complete();
      await loading;

      expect(player.playCalls, 1);
      expect(player.playing, isTrue);
    },
  );

  test(
    'gravações fora de ordem: a próxima antiga não avança de novo depois do fim da faixa',
    () async {
      await controller.playTracks(library.items);
      final stepFlush = Completer<void>();
      final completedSave = Completer<void>();
      library.saveGateQueue.addAll([stepFlush, completedSave]);

      final userNext = controller.stepNext();
      await pumpEventQueue();
      player.emitCompleted();
      await pumpEventQueue();
      completedSave.complete();
      await pumpEventQueue();
      stepFlush.complete();
      await userNext;
      await pumpEventQueue();

      expect(controller.currentTrack!.id, 'p2');
      expect(player.loadedFiles, ['/pod/p1.mp3', '/pod/p2.mp3']);
    },
  );
}
