import 'package:argy/domain/media/audio_output_format.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:argy/domain/sync/sync_library.dart';
import 'package:argy/domain/sync/sync_matching.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sync_test_support.dart';

void main() {
  test('reconhece pelo hash mesmo com origem diferente', () {
    final renames = matchSameSongs(
      [track('cel', hash: 'h', url: 'a', duration: 100)],
      [track('pc', hash: 'h', url: 'b', duration: 101)],
    );

    expect(renames, {'cel': 'pc'});
  });

  test('reconhece pela origem e duração quando o hash difere', () {
    final renames = matchSameSongs(
      [track('cel', hash: 'x', url: 'u', duration: 100)],
      [track('pc', hash: 'y', url: 'u', duration: 102)],
    );

    expect(renames, {'cel': 'pc'});
  });

  test('duração distante, origem vazia e dúvida ficam separadas', () {
    expect(
      matchSameSongs(
        [track('a', url: 'u', duration: 100)],
        [track('b', url: 'u', duration: 103)],
      ),
      isEmpty,
    );
    expect(
      matchSameSongs([track('a', url: '')], [track('b', url: '')]),
      isEmpty,
    );
    expect(
      matchSameSongs(
        [track('a', url: 'u')],
        [track('b', url: 'u'), track('c', url: 'u')],
      ),
      isEmpty,
    );
    expect(
      matchSameSongs(
        [track('a', url: 'u'), track('b', url: 'u')],
        [track('c', url: 'u')],
      ),
      isEmpty,
    );
  });

  test('o hash decide antes da origem', () {
    final renames = matchSameSongs(
      [track('cel', hash: 'h', url: 'u')],
      [track('mesmo-hash', hash: 'h', url: 'x'), track('mesma-url', url: 'u')],
    );

    expect(renames, {'cel': 'mesmo-hash'});
  });

  test('a mesma URL em provedores diferentes não é a mesma música', () {
    final drive = SyncTrack(
      id: 'pc',
      title: 'Faixa',
      author: 'Autor',
      sourceUrl: 'u',
      sourceProvider: MediaSourceProvider.googleDrive,
      durationSeconds: 100,
      category: MediaCategory.music,
      isCategoryManual: false,
      audioFormat: AudioOutputFormat.mp3,
      bitrateKbps: 320,
      createdAtEpochMs: 1,
      hasAudio: true,
    );

    expect(matchSameSongs([track('cel', url: 'u')], [drive]), isEmpty);
  });

  test('o mesmo id já é a mesma faixa e não entra em outro par', () {
    final renames = matchSameSongs(
      [track('a', hash: 'h'), track('copia', hash: 'h')],
      [track('a', hash: 'h')],
    );

    expect(renames, isEmpty);
  });

  test('quem adota o id leva as playlists junto, sem repetir', () {
    final adopted = adoptSyncIds(
      library(
        [track('cel'), track('pc')],
        [
          list('p', ['cel', 'pc']),
        ],
      ),
      {'cel': 'pc'},
    );

    expect(adopted.tracks.map((item) => item.id), ['pc', 'pc']);
    expect(adopted.playlists.single.trackIds, ['pc']);
  });
}
