import 'package:sqflite/sqflite.dart';

import '../../domain/media/media_category.dart';
import '../../domain/media/media_source_provider.dart';
import '../../domain/stats/listening_record.dart';
import '../../services/listening_stats_port.dart';
import 'sqlite_failure_translation.dart';

final class SqliteListeningStats implements ListeningStatsPort {
  const SqliteListeningStats(this._database);

  final Database _database;

  // Sem UPSERT: o SQLite do Android 7 não o tem.
  @override
  Future<void> addListening(ListeningRecord record) =>
      guardSqliteOperation('Falha ao registrar o tempo ouvido', () async {
        await _database.transaction((txn) async {
          final updated = await txn.rawUpdate(
            'UPDATE listening_daily SET listened_ms = listened_ms + ?, '
            'title = ?, author = ?, source_provider = ?, category = ? '
            'WHERE day = ? AND media_id = ?',
            [
              record.listenedMs,
              record.title,
              record.author,
              record.provider.storedValue,
              record.category.name,
              record.day,
              record.mediaId,
            ],
          );
          if (updated > 0) return;
          await txn.insert('listening_daily', {
            'day': record.day,
            'media_id': record.mediaId,
            'title': record.title,
            'author': record.author,
            'source_provider': record.provider.storedValue,
            'category': record.category.name,
            'listened_ms': record.listenedMs,
          });
        });
      });

  @override
  Future<List<ListeningRecord>> listFrom(String? firstDay) =>
      guardSqliteOperation('Falha ao ler as estatísticas', () async {
        final rows = await _database.query(
          'listening_daily',
          where: firstDay == null ? null : 'day >= ?',
          whereArgs: firstDay == null ? null : [firstDay],
          orderBy: 'day ASC, media_id ASC',
        );
        return rows.map(_mapRow).toList(growable: false);
      });

  @override
  Future<void> clear() =>
      guardSqliteOperation('Falha ao apagar as estatísticas', () async {
        await _database.delete('listening_daily');
      });
}

ListeningRecord _mapRow(Map<String, Object?> row) => ListeningRecord(
  day: row['day']! as String,
  mediaId: row['media_id']! as String,
  title: row['title']! as String,
  author: row['author']! as String,
  provider: MediaSourceProvider.parseStoredValue(
    row['source_provider']! as String,
  ),
  category: MediaCategory.parseStoredValue(row['category']! as String),
  listenedMs: row['listened_ms']! as int,
);
