import 'package:argy/adapters/sqlite/sqlite_media_library.dart';
import 'package:argy/adapters/sqlite/sqlite_playlist_library.dart';
import 'package:argy/domain/media/audio_output_format.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../support/open_test_database.dart';

NewMediaItemRecord _media(
  String id, {
  int durationSeconds = 180,
  String? coverArtPath,
}) => NewMediaItemRecord(
  id: id,
  title: 'Faixa $id',
  author: 'Autor',
  sourceUrl: 'https://youtu.be/$id',
  sourceProvider: MediaSourceProvider.youtube,
  durationSeconds: durationSeconds,
  audioFormat: AudioOutputFormat.mp3,
  bitrateKbps: 320,
  filePath: '/music/$id.mp3',
  coverArtPath: coverArtPath,
  createdAtEpochMs: 1,
);

void main() {
  late Database database;
  late SqliteMediaLibrary media;
  late SqlitePlaylistLibrary playlists;

  setUp(() async {
    database = await openInMemoryArgyDatabase();
    media = SqliteMediaLibrary(database);
    playlists = SqlitePlaylistLibrary(database);
  });

  tearDown(() => database.close());

  test(
    'previewCovers respeita a ordem e limita às 4 primeiras faixas',
    () async {
      for (final i in [1, 2, 3, 4, 5]) {
        await media.insertMediaItem(
          _media(
            'm$i',
            durationSeconds: i == 3 ? 2000 : 180,
            coverArtPath: i == 2 ? null : '/covers/m$i.jpg',
          ),
        );
      }
      await playlists.createPlaylist('p', 'Top', 10);
      await playlists.addTracksToPlaylist('p', ['m4', 'm2', 'm1', 'm3', 'm5']);

      final summary = (await playlists.listPlaylists()).single;

      expect(summary.trackCount, 5);
      expect(
        summary.previewCovers.map((c) => (c.coverArtPath, c.category)).toList(),
        [
          ('/covers/m4.jpg', MediaCategory.music),
          (null, MediaCategory.music),
          ('/covers/m1.jpg', MediaCategory.music),
          ('/covers/m3.jpg', MediaCategory.podcast),
        ],
      );
    },
  );

  test('previewCovers isola múltiplas playlists e playlist vazia', () async {
    for (final id in ['a', 'b', 'c', 'd', 'e', 'f', 'g']) {
      await media.insertMediaItem(_media(id, coverArtPath: '/covers/$id.jpg'));
    }
    await playlists.createPlaylist('p1', 'Vazia', 1);
    await playlists.createPlaylist('p2', 'Cheia', 2);
    await playlists.createPlaylist('p3', 'Segunda', 3);
    await playlists.addTracksToPlaylist('p2', ['b', 'a', 'c', 'd']);
    await playlists.addTracksToPlaylist('p3', ['g', 'f', 'e']);

    final summaries = {
      for (final item in await playlists.listPlaylists()) item.id: item,
    };

    expect(summaries['p1']!.previewCovers, isEmpty);
    expect(summaries['p2']!.previewCovers.map((c) => c.coverArtPath), [
      '/covers/b.jpg',
      '/covers/a.jpg',
      '/covers/c.jpg',
      '/covers/d.jpg',
    ]);
    expect(summaries['p3']!.previewCovers.map((c) => c.coverArtPath), [
      '/covers/g.jpg',
      '/covers/f.jpg',
      '/covers/e.jpg',
    ]);
  });

  test(
    'previewCovers atualiza após remover faixa da playlist ou apagar mídia',
    () async {
      for (final id in ['a', 'b', 'c', 'd', 'e']) {
        await media.insertMediaItem(
          _media(id, coverArtPath: '/covers/$id.jpg'),
        );
      }
      await playlists.createPlaylist('p', 'Lista', 1);
      await playlists.addTracksToPlaylist('p', ['a', 'b', 'c', 'd', 'e']);

      await playlists.removeTrackFromPlaylist('p', 'b');
      await media.deleteMediaItem('a');

      final summary = (await playlists.listPlaylists()).single;
      expect(summary.previewCovers.map((c) => c.coverArtPath), [
        '/covers/c.jpg',
        '/covers/d.jpg',
        '/covers/e.jpg',
      ]);
    },
  );
}
