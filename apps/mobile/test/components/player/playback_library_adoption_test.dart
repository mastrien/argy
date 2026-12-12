import 'package:argy/components/player/playback_controller.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/entry_test_data.dart';
import '../../support/in_memory_library_ports.dart';
import '../../support/test_playback.dart';

MediaItem _podcast(String id, {int position = 100, String title = 'Ep'}) =>
    MediaItem(
      id: id,
      title: title,
      author: 'Autor',
      sourceUrl: 'https://youtu.be/$id',
      sourceProvider: entryItem(id).sourceProvider,
      durationSeconds: 3000,
      category: MediaCategory.podcast,
      isCategoryManual: false,
      audioFormat: entryItem(id).audioFormat,
      bitrateKbps: 320,
      filePath: '/$id.mp3',
      lastPositionSeconds: position,
      createdAtEpochMs: 1,
    );

void main() {
  late InMemoryMediaLibrary library;
  late PlayerRig rig;

  setUp(() async {
    library = InMemoryMediaLibrary([_podcast('cel'), _podcast('b')]);
    rig = buildTestPlayback(library);
    await rig.controller.playTracks(library.items, startTrackId: 'cel');
    await rig.controller.togglePlay();
  });
  tearDown(() => rig.controller.dispose());

  /// O que a sincronização faz no banco antes de avisar o player.
  Future<void> adopt(
    List<MediaItem> items, [
    Map<String, String> renames = const {},
  ]) async {
    library.items
      ..clear()
      ..addAll(items);
    await rig.controller.adoptLibrary(renames, items);
  }

  test('pausado, segue a posição vinda do PC e não grava a antiga', () async {
    expect(rig.controller.isPlaying, isFalse);

    await adopt(
      [_podcast('pc', position: 2000, title: 'Do PC'), _podcast('b')],
      {'cel': 'pc'},
    );

    expect(rig.controller.currentTrack?.id, 'pc');
    expect(rig.controller.currentTrack?.title, 'Do PC');
    expect(rig.controller.positionSeconds, 2000);
    expect(rig.player.seeks.last, const Duration(seconds: 2000));
    await rig.controller.selectFromQueue(rig.controller.queue.tracks.last);
    expect(library.items.first.lastPositionSeconds, 2000);
  });

  test('tocando, a posição ouvida continua', () async {
    await rig.controller.togglePlay();
    final listening = rig.controller.positionSeconds;

    await adopt([_podcast('cel', position: 2000), _podcast('b')]);

    expect(rig.controller.positionSeconds, listening);
  });

  test('o intervalo de gravação conta da posição adotada', () async {
    await adopt([_podcast('pc', position: 2000), _podcast('b')], {'cel': 'pc'});
    await rig.controller.togglePlay();

    rig.player.emitPosition(2001);
    await Future<void>.delayed(Duration.zero);

    // Um segundo depois ainda não é hora de gravar.
    expect(library.items.first.lastPositionSeconds, 2000);
  });

  test('entrada sem áudio não fica na fila', () async {
    final ghost = entryItem('b');

    await adopt([_podcast('cel'), ghost]);

    expect(rig.controller.queue.tracks.map((track) => track.id), ['cel']);
  });

  test('a faixa carregada que virou entrada continua a mesma', () async {
    await adopt([entryItem('cel'), _podcast('b')]);

    expect(rig.controller.currentTrack?.filePath, '/cel.mp3');
    expect(rig.controller.queue.tracks, hasLength(2));
  });

  test('tocando, a faixa apagada dá lugar à próxima', () async {
    await rig.controller.togglePlay();

    await adopt([_podcast('b')]);

    expect(rig.controller.currentTrack?.id, 'b');
    expect(rig.player.loadedFiles.last, '/b.mp3');
    expect(rig.controller.isPlaying, isTrue);
  });

  test('parado, a faixa apagada desfaz a fila', () async {
    await adopt([_podcast('b')]);

    expect(rig.controller.currentTrack, isNull);
    expect(rig.controller.queue.tracks, isEmpty);
    expect(rig.player.loadedFiles, ['/cel.mp3']);
  });

  test('faixa que saiu da biblioteca sai da fila', () async {
    await adopt([_podcast('cel')]);
    expect(rig.controller.queue.tracks.map((track) => track.id), ['cel']);

    await adopt(const []);

    expect(rig.controller.currentTrack, isNull);
    expect(rig.controller.isPlaying, isFalse);
  });

  test('grava a posição atual quando pedem', () async {
    await rig.controller.seekTo(250);
    library.items[0] = _podcast('cel', position: 0);

    await rig.controller.flushPosition();

    expect(library.items.first.lastPositionSeconds, 250);
  });
}
