import 'package:argy/domain/media/empty_entry.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:argy/domain/playback/playback_queue.dart';
import 'package:argy/domain/playback/playback_queue_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/entry_test_data.dart';
import '../support/in_memory_library_ports.dart';

void main() {
  test('procura pelo hash, depois pela origem, e nunca na dúvida', () async {
    final library = InMemoryMediaLibrary();
    await library.insertMediaItem(
      entryRecord('hash', url: 'u1', audioHash: 'h'),
    );
    await library.insertMediaItem(entryRecord('fonte', url: 'u2'));
    await library.insertMediaItem(
      entryRecord('com-arquivo', url: 'u3', filePath: '/a.mp3'),
    );
    String? find(String url, {String? hash, int duration = 200}) =>
        findEmptyEntry(
          library.items,
          sourceProvider: MediaSourceProvider.youtube,
          sourceUrl: url,
          durationSeconds: duration,
          audioHash: hash,
        )?.id;

    expect(find('u2', hash: 'h'), 'hash');
    expect(find('u2', hash: 'outro', duration: 202), 'fonte');
    expect(find('u2', duration: 203), isNull);
    expect(find(''), isNull);
    expect(find('u3'), isNull);
    await library.insertMediaItem(entryRecord('outra', url: 'u2'));
    expect(find('u2'), isNull);
  });

  test('uma entrada sem áudio nunca entra na fila', () {
    final MediaItem local = entryItem('a', filePath: '/a.mp3');
    final MediaItem remote = entryItem('b');

    final queue = startPlaybackQueue(tracks: [remote, local]);

    expect(queue.tracks.map((track) => track.id), ['a']);
    for (final placement in QueuePlacement.values) {
      expect(enqueueTrack(queue, remote, placement), same(queue));
    }
    expect(startPlaybackQueue(tracks: [remote]).tracks, isEmpty);
    expect(
      enqueueTrack(const PlaybackQueue(), remote, QueuePlacement.end).tracks,
      isEmpty,
    );
  });
}
