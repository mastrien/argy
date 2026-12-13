import 'dart:math';

import 'package:sqflite/sqflite.dart';

import '../../domain/stats/listening_record.dart';
import '../../domain/sync/sync_listening_wire.dart';
import '../../services/sync/sync_library_ports.dart';
import 'sqlite_failure_translation.dart';
import 'sqlite_listening_stats.dart';

final class SqliteSyncListening implements SyncListeningPort {
  const SqliteSyncListening(this._database);

  final Database _database;

  @override
  Future<String> deviceId() =>
      guardSqliteOperation('Falha ao identificar este aparelho', () async {
        final random = Random.secure();
        final candidate = [
          for (var i = 0; i < 16; i++)
            random.nextInt(256).toRadixString(16).padLeft(2, '0'),
        ].join();
        await _database.insert('sync_device', {
          'id': 1,
          'device_id': candidate,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
        final rows = await _database.query('sync_device');
        return rows.single['device_id']! as String;
      });

  @override
  Future<List<ListeningRecord>> ownRecords() =>
      guardSqliteOperation('Falha ao ler as estatísticas', () async {
        final rows = await _database.query(
          'listening_daily',
          orderBy: 'day DESC, media_id ASC',
          limit: maxSyncListeningRecords,
        );
        return rows.map(mapListeningRow).toList(growable: false);
      });

  @override
  Future<void> replacePeer(String peerId, List<ListeningRecord> records) =>
      guardSqliteOperation('Falha ao guardar as estatísticas', () async {
        await _database.transaction((txn) async {
          await txn.delete(
            'listening_peer',
            where: 'peer_id = ?',
            whereArgs: [peerId],
          );
          final batch = txn.batch();
          for (final record in records) {
            batch.insert('listening_peer', {
              'peer_id': peerId,
              'day': record.day,
              'media_id': record.mediaId,
              'title': record.title,
              'author': record.author,
              'source_provider': record.provider.storedValue,
              'category': record.category.name,
              'listened_ms': record.listenedMs,
            }, conflictAlgorithm: ConflictAlgorithm.replace);
          }
          await batch.commit(noResult: true);
        });
      });
}
