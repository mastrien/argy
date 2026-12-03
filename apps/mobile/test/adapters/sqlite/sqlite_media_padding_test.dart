import 'package:argy/adapters/sqlite/argy_sqlite_schema.dart';
import 'package:argy/adapters/sqlite/sqlite_media_library.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/media/audio_output_format.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:argy/domain/media/media_playback_padding.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../support/open_test_database.dart';

void main() {
  test(
    'migra tabela media_items legada sem padding de forma idempotente',
    () async {
      sqfliteFfiInit();
      final database = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
      );
      addTearDown(database.close);

      await database.execute('''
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
        audio_hash TEXT,
        last_position_seconds INTEGER NOT NULL DEFAULT 0,
        created_at_epoch_ms INTEGER NOT NULL
      )
    ''');
      await database.insert('media_items', {
        'id': 'legacy-1',
        'title': 'Antiga',
        'author': 'Banda',
        'source_url': 'https://youtu.be/legacy',
        'source_provider': 'youtube',
        'duration_seconds': 240,
        'category': 'music',
        'is_category_manual': 0,
        'audio_format': 'mp3',
        'bitrate_kbps': 320,
        'file_path': '/music/legacy.mp3',
        'last_position_seconds': 0,
        'created_at_epoch_ms': 1,
      });

      await initializeArgySqliteSchema(database);
      await initializeArgySqliteSchema(database);

      final library = SqliteMediaLibrary(database);
      final items = await library.listMediaItems(const MediaLibraryFilter());
      expect(items.single.id, 'legacy-1');
      expect(items.single.playbackStartSeconds, 0);
      expect(items.single.playbackEndSeconds, isNull);
    },
  );

  test('persiste, atualiza, limpa e valida padding no SQLite', () async {
    final database = await openInMemoryArgyDatabase();
    addTearDown(database.close);
    final library = SqliteMediaLibrary(database);

    final inserted = await library.insertMediaItem(
      const NewMediaItemRecord(
        id: 'm1',
        title: 'Faixa',
        author: 'Autor',
        sourceUrl: 'https://youtu.be/m1',
        sourceProvider: MediaSourceProvider.youtube,
        durationSeconds: 240,
        audioFormat: AudioOutputFormat.mp3,
        bitrateKbps: 320,
        filePath: '/music/m1.mp3',
        playbackStartSeconds: 10,
        playbackEndSeconds: 202,
        createdAtEpochMs: 1,
      ),
    );
    expect(
      (inserted.playbackStartSeconds, inserted.playbackEndSeconds),
      (10, 202),
    );

    final updated = await library.updateMediaMetadata(
      'm1',
      title: 'Faixa 2',
      author: 'Autor 2',
      playbackPadding: const MediaPlaybackPadding(
        startSeconds: 5,
        endSeconds: 180,
      ),
    );
    expect(
      (updated.playbackStartSeconds, updated.playbackEndSeconds),
      (5, 180),
    );

    final cleared = await library.updateMediaMetadata(
      'm1',
      title: 'Faixa 2',
      author: 'Autor 2',
      playbackPadding: const MediaPlaybackPadding(
        startSeconds: 0,
        endSeconds: null,
      ),
    );
    expect(
      (cleared.playbackStartSeconds, cleared.playbackEndSeconds),
      (0, null),
    );

    await expectLater(
      library.updateMediaMetadata(
        'm1',
        title: 'Faixa 2',
        author: 'Autor 2',
        playbackPadding: const MediaPlaybackPadding(
          startSeconds: 200,
          endSeconds: 180,
        ),
      ),
      throwsA(isA<ArgyInvalidInputError>()),
    );
  });
}
