import 'package:sqflite/sqflite.dart';

import '../../domain/sync/sync_library.dart';
import '../../domain/sync/sync_side_changes.dart';
import '../../services/sync/sync_library_ports.dart';
import 'sqlite_failure_translation.dart';
import 'sqlite_media_row_mapping.dart';

/// Colunas que guardam o `id` de uma faixa além da própria `media_items`.
const List<(String, String)> _mediaIdReferences = [
  ('playlist_tracks', 'media_id'),
  ('listening_daily', 'media_id'),
  ('playback_events', 'media_id'),
  ('playback_events', 'previous_media_id'),
  ('download_jobs', 'result_media_id'),
];

final class SqliteSyncLibrary implements SyncLibraryPort {
  const SqliteSyncLibrary(this._database);

  final Database _database;

  @override
  Future<SyncLibrary> read() => guardSqliteOperation(
    'Falha ao ler a biblioteca para sincronizar',
    () => _database.transaction(
      (txn) async => SyncLibrary(
        tracks: await _readTracks(txn),
        playlists: await _readPlaylists(txn),
      ),
    ),
  );

  Future<List<SyncTrack>> _readTracks(Transaction txn) async {
    final played = {
      for (final row in await txn.rawQuery(
        'SELECT media_id, MAX(occurred_at_epoch_ms) AS at '
        'FROM playback_events GROUP BY media_id',
      ))
        row['media_id']! as String: row['at']! as int,
    };
    final rows = await txn.query(
      'media_items',
      columns: mediaItemColumns.split(', '),
      orderBy: 'id',
    );
    return [
      for (final item in rows.map(mapMediaItemRow))
        SyncTrack(
          id: item.id,
          title: item.title,
          author: item.author,
          sourceUrl: item.sourceUrl,
          sourceProvider: item.sourceProvider,
          durationSeconds: item.durationSeconds,
          category: item.category,
          isCategoryManual: item.isCategoryManual,
          audioFormat: item.audioFormat,
          bitrateKbps: item.bitrateKbps,
          createdAtEpochMs: item.createdAtEpochMs,
          hasAudio: item.hasLocalAudio,
          hasCover: item.coverArtPath != null,
          audioHash: item.audioHash,
          playbackStartSeconds: item.playbackStartSeconds,
          playbackEndSeconds: item.playbackEndSeconds,
          lastPositionSeconds: item.lastPositionSeconds,
          lastPlayedAtEpochMs: played[item.id],
        ),
    ];
  }

  Future<List<SyncPlaylist>> _readPlaylists(Transaction txn) async {
    final tracks = <String, List<String>>{};
    for (final row in await txn.query(
      'playlist_tracks',
      orderBy: 'playlist_id, position',
    )) {
      (tracks[row['playlist_id']! as String] ??= []).add(
        row['media_id']! as String,
      );
    }
    return [
      for (final row in await txn.query('playlists', orderBy: 'id'))
        SyncPlaylist(
          id: row['id']! as String,
          name: row['name']! as String,
          createdAtEpochMs: row['created_at_epoch_ms']! as int,
          trackIds: tracks[row['id']] ?? const [],
        ),
    ];
  }

  @override
  Future<void> apply(Map<String, String> renames, SyncSideChanges changes) =>
      guardSqliteOperation(
        'Falha ao aplicar a sincronização',
        () => _database.transaction((txn) async {
          await _rename(txn, renames);
          for (final id in changes.removedEntryIds) {
            await txn.delete(
              'media_items',
              where: "id = ? AND file_path = ''",
              whereArgs: [id],
            );
          }
          for (final track in changes.newTracks) {
            await _insertEntry(txn, track);
          }
          for (final track in changes.updatedTracks) {
            await txn.update(
              'media_items',
              _editable(track),
              where: 'id = ?',
              whereArgs: [track.id],
            );
          }
          for (final id in changes.removedPlaylistIds) {
            await txn.delete('playlists', where: 'id = ?', whereArgs: [id]);
          }
          for (final playlist in changes.savedPlaylists) {
            await _savePlaylist(txn, playlist);
          }
        }),
      );

  Future<void> _rename(Transaction txn, Map<String, String> renames) async {
    // As referências só voltam a bater no fim da transação.
    await txn.execute('PRAGMA defer_foreign_keys = ON');
    for (final MapEntry(key: from, value: to) in renames.entries) {
      await txn.update(
        'media_items',
        {'id': to},
        where: 'id = ?',
        whereArgs: [from],
      );
      await _foldListeningDays(txn, from: from, to: to);
      for (final (table, column) in _mediaIdReferences) {
        await txn.update(
          table,
          {column: to},
          where: '$column = ?',
          whereArgs: [from],
        );
      }
    }
  }

  /// A chave é (dia, faixa) e o histórico sobrevive à exclusão: os dois `id`
  /// podem ter escutas no mesmo dia. Soma antes de trocar. Sem UPSERT, que o
  /// SQLite do Android antigo não tem.
  Future<void> _foldListeningDays(
    Transaction txn, {
    required String from,
    required String to,
  }) async {
    await txn.rawUpdate(
      'UPDATE listening_daily SET listened_ms = listened_ms + '
      '(SELECT s.listened_ms FROM listening_daily s '
      'WHERE s.day = listening_daily.day AND s.media_id = ?) '
      'WHERE media_id = ? AND day IN '
      '(SELECT day FROM listening_daily WHERE media_id = ?)',
      [from, to, from],
    );
    await txn.rawDelete(
      'DELETE FROM listening_daily WHERE media_id = ? AND day IN '
      '(SELECT day FROM listening_daily WHERE media_id = ?)',
      [from, to],
    );
  }

  Map<String, Object?> _editable(SyncTrack track) => {
    'title': track.title,
    'author': track.author,
    'category': track.category.name,
    'is_category_manual': track.isCategoryManual ? 1 : 0,
    'playback_start_seconds': track.playbackStartSeconds,
    'playback_end_seconds': track.playbackEndSeconds,
    'last_position_seconds': track.lastPositionSeconds,
  };

  Future<void> _insertEntry(Transaction txn, SyncTrack track) =>
      txn.insert('media_items', {
        'id': track.id,
        'source_url': track.sourceUrl,
        'source_provider': track.sourceProvider.storedValue,
        'duration_seconds': track.durationSeconds,
        'audio_format': track.audioFormat.name,
        'bitrate_kbps': track.bitrateKbps,
        'file_path': '',
        'audio_hash': track.audioHash,
        'created_at_epoch_ms': track.createdAtEpochMs,
        ..._editable(track),
      }, conflictAlgorithm: ConflictAlgorithm.ignore);

  Future<void> _savePlaylist(Transaction txn, SyncPlaylist playlist) async {
    final renamed = await txn.update(
      'playlists',
      {'name': playlist.name},
      where: 'id = ?',
      whereArgs: [playlist.id],
    );
    if (renamed == 0) {
      await txn.insert('playlists', {
        'id': playlist.id,
        'name': playlist.name,
        'created_at_epoch_ms': playlist.createdAtEpochMs,
      });
    }
    await txn.delete(
      'playlist_tracks',
      where: 'playlist_id = ?',
      whereArgs: [playlist.id],
    );
    var position = 0;
    for (final mediaId in playlist.trackIds) {
      // Só entra o que existe.
      await txn.execute(
        'INSERT INTO playlist_tracks (playlist_id, media_id, position) '
        'SELECT ?, id, ? FROM media_items WHERE id = ?',
        [playlist.id, position, mediaId],
      );
      final changed = await txn.rawQuery('SELECT changes() AS total');
      position += changed.single['total']! as int;
    }
  }
}
