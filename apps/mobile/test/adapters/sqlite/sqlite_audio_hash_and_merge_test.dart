import 'dart:io';

import 'package:argy/adapters/sqlite/open_argy_database.dart';
import 'package:argy/adapters/sqlite/sqlite_media_library.dart';
import 'package:argy/adapters/sqlite/sqlite_playlist_library.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/media/audio_output_format.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../support/open_test_database.dart';

NewMediaItemRecord _record(
  String id, {
  String? audioHash,
  int createdAtEpochMs = 10,
}) => NewMediaItemRecord(
  id: id,
  title: 'Faixa $id',
  author: 'Autor',
  sourceUrl: 'https://youtu.be/$id',
  sourceProvider: MediaSourceProvider.youtube,
  durationSeconds: 180,
  audioFormat: AudioOutputFormat.mp3,
  bitrateKbps: 320,
  filePath: '/music/$id.mp3',
  audioHash: audioHash,
  createdAtEpochMs: createdAtEpochMs,
);

void main() {
  setUpAll(sqfliteFfiInit);

  test(
    'migra media_items legada sem audio_hash, cria índice e é idempotente',
    () async {
      final dir = Directory.systemTemp.createTempSync('argy-hash-mig-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final path = '${dir.path}/argy.db';
      final legacy = await databaseFactoryFfi.openDatabase(path);
      await legacy.execute('''
CREATE TABLE media_items (
  id TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  author TEXT NOT NULL,
  source_url TEXT NOT NULL,
  source_provider TEXT NOT NULL,
  duration_seconds INTEGER NOT NULL,
  category TEXT NOT NULL,
  is_category_manual INTEGER NOT NULL DEFAULT 0,
  audio_format TEXT NOT NULL,
  bitrate_kbps INTEGER NOT NULL,
  file_path TEXT NOT NULL,
  cover_art_path TEXT,
  last_position_seconds INTEGER NOT NULL DEFAULT 0,
  created_at_epoch_ms INTEGER NOT NULL
)''');
      await legacy.insert('media_items', {
        'id': 'legada',
        'title': 'Antiga',
        'author': 'Autor',
        'source_url': 'https://youtu.be/1',
        'source_provider': 'youtube',
        'duration_seconds': 200,
        'category': 'music',
        'is_category_manual': 0,
        'audio_format': 'mp3',
        'bitrate_kbps': 320,
        'file_path': '/music/legada.mp3',
        'last_position_seconds': 0,
        'created_at_epoch_ms': 1,
      });
      await legacy.close();

      for (var attempt = 0; attempt < 2; attempt++) {
        final db = await openArgyDatabase(databaseFactoryFfi, path);
        final media = SqliteMediaLibrary(db);
        final item = (await media.listMediaItems(
          const MediaLibraryFilter(),
        )).single;
        expect(item.id, 'legada');
        expect(item.audioHash, isNull);
        final indexes = await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'index' "
          "AND name = 'idx_media_items_audio_hash'",
        );
        expect(indexes, hasLength(1));
        await db.close();
      }
    },
  );

  test(
    'findByAudioHash devolve a mais antiga e updateAudioHash persiste',
    () async {
      final db = await openInMemoryArgyDatabase();
      addTearDown(db.close);
      final media = SqliteMediaLibrary(db);
      final hash = 'a' * 64;

      await media.insertMediaItem(_record('nova', createdAtEpochMs: 200));
      await media.insertMediaItem(
        _record('antiga', audioHash: hash, createdAtEpochMs: 100),
      );
      await media.updateAudioHash('nova', hash);

      final found = await media.findByAudioHash(hash);
      expect(found?.id, 'antiga');
      expect(await media.findByAudioHash('b' * 64), isNull);

      await expectLater(
        media.updateAudioHash('inexistente', hash),
        throwsA(isA<ArgyNotFoundError>()),
      );
    },
  );

  test(
    'replaceTrackInPlaylists preserva posição e evita PK duplicada',
    () async {
      final db = await openInMemoryArgyDatabase();
      addTearDown(db.close);
      final media = SqliteMediaLibrary(db);
      final playlists = SqlitePlaylistLibrary(db);

      for (final id in ['kept', 'dup', 'other']) {
        await media.insertMediaItem(_record(id));
      }
      await playlists.createPlaylist('p1', 'Só duplicata', 1);
      await playlists.addTracksToPlaylist('p1', ['other', 'dup']);
      await playlists.createPlaylist('p2', 'Já tem mantida', 2);
      await playlists.addTracksToPlaylist('p2', ['kept', 'dup', 'other']);

      await playlists.replaceTrackInPlaylists('dup', 'kept');

      expect((await playlists.listPlaylistTracks('p1')).map((t) => t.id), [
        'other',
        'kept',
      ]);
      expect((await playlists.listPlaylistTracks('p2')).map((t) => t.id), [
        'kept',
        'other',
      ]);
    },
  );
}
