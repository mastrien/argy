import 'package:sqflite/sqflite.dart';

import '../../domain/argy_error.dart';
import '../../domain/media/media_category.dart';
import '../../domain/media/media_item.dart';
import '../../domain/media/playlist_summary.dart';
import '../../services/playlist_library_port.dart';
import 'sqlite_failure_translation.dart';
import 'sqlite_media_row_mapping.dart';

final class SqlitePlaylistLibrary implements PlaylistLibraryPort {
  const SqlitePlaylistLibrary(this._database);

  final Database _database;

  @override
  Future<PlaylistSummary> createPlaylist(
    String playlistId,
    String name,
    int createdAtEpochMs,
  ) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ArgyInvalidInputError(
        'O nome da playlist não pode estar vazio.',
      );
    }
    return guardSqliteOperation('Falha ao criar a playlist', () async {
      await _database.insert('playlists', {
        'id': playlistId,
        'name': trimmed,
        'created_at_epoch_ms': createdAtEpochMs,
      });
      return PlaylistSummary(
        id: playlistId,
        name: trimmed,
        trackCount: 0,
        createdAtEpochMs: createdAtEpochMs,
      );
    });
  }

  @override
  Future<List<PlaylistSummary>> listPlaylists() =>
      guardSqliteOperation('Falha ao listar as playlists', () async {
        final rows = await _database.rawQuery('''
SELECT p.id, p.name, COUNT(pt.media_id) AS track_count, p.created_at_epoch_ms
FROM playlists p
LEFT JOIN playlist_tracks pt ON pt.playlist_id = p.id
GROUP BY p.id
ORDER BY p.created_at_epoch_ms DESC, p.name ASC''');
        final coversByPlaylist = await _loadPreviewCovers();
        return rows
            .map((row) {
              final id = row['id']! as String;
              return PlaylistSummary(
                id: id,
                name: row['name']! as String,
                trackCount: row['track_count']! as int,
                createdAtEpochMs: row['created_at_epoch_ms']! as int,
                previewCovers: coversByPlaylist[id] ?? const [],
              );
            })
            .toList(growable: false);
      });

  // Subconsulta correlacionada evita window functions, ausentes no SQLite do
  // Android API 24.
  Future<Map<String, List<PlaylistCoverTile>>> _loadPreviewCovers() async {
    final rows = await _database.rawQuery('''
SELECT pt.playlist_id, m.cover_art_path, m.category
FROM playlist_tracks pt
INNER JOIN media_items m ON m.id = pt.media_id
WHERE (
  SELECT COUNT(*) FROM playlist_tracks pt2
  WHERE pt2.playlist_id = pt.playlist_id
    AND (pt2.position < pt.position
      OR (pt2.position = pt.position AND pt2.media_id < pt.media_id))
) < 4
ORDER BY pt.playlist_id ASC, pt.position ASC, pt.media_id ASC''');
    final grouped = <String, List<PlaylistCoverTile>>{};
    for (final row in rows) {
      final playlistId = row['playlist_id']! as String;
      final list = grouped.putIfAbsent(playlistId, () => []);
      if (list.length >= 4) continue;
      list.add(
        PlaylistCoverTile(
          category: MediaCategory.parseStoredValue(row['category']! as String),
          coverArtPath: row['cover_art_path'] as String?,
        ),
      );
    }
    return grouped;
  }

  @override
  Future<void> deletePlaylist(String playlistId) =>
      guardSqliteOperation('Falha ao excluir a playlist', () async {
        final affected = await _database.delete(
          'playlists',
          where: 'id = ?',
          whereArgs: [playlistId],
        );
        if (affected == 0) throw _playlistNotFound(playlistId);
      });

  @override
  Future<void> addTrackToPlaylist(String playlistId, String mediaId) =>
      addTracksToPlaylist(playlistId, [mediaId]);

  @override
  Future<void> addTracksToPlaylist(String playlistId, List<String> mediaIds) =>
      guardSqliteOperation('Falha ao adicionar à playlist', () async {
        await _database.transaction((txn) async {
          if (!await _exists(txn, 'playlists', playlistId)) {
            throw _playlistNotFound(playlistId);
          }
          var position = await _nextPosition(txn, playlistId);
          for (final mediaId in mediaIds) {
            if (!await _exists(txn, 'media_items', mediaId)) {
              throw ArgyNotFoundError("Áudio '$mediaId' não encontrado.");
            }
            // Faixa repetida é ignorada sem consumir a posição.
            final isPresent = await _contains(txn, playlistId, mediaId);
            if (isPresent) continue;
            await txn.insert('playlist_tracks', {
              'playlist_id': playlistId,
              'media_id': mediaId,
              'position': position++,
            });
          }
        });
      });

  @override
  Future<void> removeTrackFromPlaylist(String playlistId, String mediaId) =>
      guardSqliteOperation('Falha ao remover da playlist', () async {
        await _database.delete(
          'playlist_tracks',
          where: 'playlist_id = ? AND media_id = ?',
          whereArgs: [playlistId, mediaId],
        );
      });

  @override
  Future<void> replaceTrackInPlaylists(
    String removedMediaId,
    String keptMediaId,
  ) => guardSqliteOperation('Falha ao migrar playlists', () async {
    if (removedMediaId == keptMediaId) return;
    await _database.transaction((txn) async {
      final rows = await txn.query(
        'playlist_tracks',
        columns: ['playlist_id'],
        where: 'media_id = ?',
        whereArgs: [removedMediaId],
      );
      for (final row in rows) {
        final playlistId = row['playlist_id']! as String;
        if (await _contains(txn, playlistId, keptMediaId)) {
          await txn.delete(
            'playlist_tracks',
            where: 'playlist_id = ? AND media_id = ?',
            whereArgs: [playlistId, removedMediaId],
          );
        } else {
          await txn.update(
            'playlist_tracks',
            {'media_id': keptMediaId},
            where: 'playlist_id = ? AND media_id = ?',
            whereArgs: [playlistId, removedMediaId],
          );
        }
      }
    });
  });

  @override
  Future<List<MediaItem>> listPlaylistTracks(
    String playlistId,
  ) => guardSqliteOperation('Falha ao listar as faixas', () async {
    final rows = await _database.rawQuery(
      'SELECT ${mediaItemColumns.split(', ').map((c) => 'm.$c').join(', ')} '
      'FROM playlist_tracks pt '
      'INNER JOIN media_items m ON m.id = pt.media_id '
      'WHERE pt.playlist_id = ? ORDER BY pt.position ASC',
      [playlistId],
    );
    return rows.map(mapMediaItemRow).toList(growable: false);
  });

  Future<bool> _exists(DatabaseExecutor db, String table, String id) async {
    final rows = await db.rawQuery(
      'SELECT 1 FROM $table WHERE id = ? LIMIT 1',
      [id],
    );
    return rows.isNotEmpty;
  }

  Future<int> _nextPosition(DatabaseExecutor db, String playlistId) async {
    final rows = await db.rawQuery(
      'SELECT COALESCE(MAX(position) + 1, 0) AS next_position '
      'FROM playlist_tracks WHERE playlist_id = ?',
      [playlistId],
    );
    return rows.single['next_position']! as int;
  }

  Future<bool> _contains(
    DatabaseExecutor db,
    String playlistId,
    String mediaId,
  ) async {
    final rows = await db.rawQuery(
      'SELECT 1 FROM playlist_tracks WHERE playlist_id = ? AND media_id = ? '
      'LIMIT 1',
      [playlistId, mediaId],
    );
    return rows.isNotEmpty;
  }

  ArgyNotFoundError _playlistNotFound(String playlistId) =>
      ArgyNotFoundError("Playlist '$playlistId' não encontrada.");
}
