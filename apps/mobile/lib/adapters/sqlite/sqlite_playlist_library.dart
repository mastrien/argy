import 'package:sqflite/sqflite.dart';

import '../../domain/argy_error.dart';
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
        return rows
            .map(
              (row) => PlaylistSummary(
                id: row['id']! as String,
                name: row['name']! as String,
                trackCount: row['track_count']! as int,
                createdAtEpochMs: row['created_at_epoch_ms']! as int,
              ),
            )
            .toList(growable: false);
      });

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
      guardSqliteOperation('Falha ao adicionar à playlist', () async {
        await _database.transaction((txn) async {
          if (!await _exists(txn, 'playlists', playlistId)) {
            throw _playlistNotFound(playlistId);
          }
          if (!await _exists(txn, 'media_items', mediaId)) {
            throw ArgyNotFoundError("Áudio '$mediaId' não encontrado.");
          }
          final next = await txn.rawQuery(
            'SELECT COALESCE(MAX(position) + 1, 0) AS next_position '
            'FROM playlist_tracks WHERE playlist_id = ?',
            [playlistId],
          );
          await txn.insert('playlist_tracks', {
            'playlist_id': playlistId,
            'media_id': mediaId,
            'position': next.single['next_position'],
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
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

  ArgyNotFoundError _playlistNotFound(String playlistId) =>
      ArgyNotFoundError("Playlist '$playlistId' não encontrada.");
}
