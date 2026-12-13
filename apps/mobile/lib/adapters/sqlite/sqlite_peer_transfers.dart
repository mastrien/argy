import 'package:sqflite/sqflite.dart';

import '../../domain/sync/peer_transfer.dart';
import '../../services/sync/peer_transfer_log.dart';
import 'sqlite_failure_translation.dart';

final class SqlitePeerTransfers implements PeerTransferLogPort {
  const SqlitePeerTransfers(this._database);

  final Database _database;

  @override
  Future<int> start(String trackId, String title, int atEpochMs) =>
      guardSqliteOperation('Falha ao registrar o download', () async {
        return _database.insert('peer_transfers', {
          'media_id': trackId,
          'title': title,
          'started_at_epoch_ms': atEpochMs,
          'status': PeerTransferStatus.running.name,
        });
      });

  @override
  Future<void> finish(int id, {String? failure}) =>
      guardSqliteOperation('Falha ao registrar o download', () async {
        final status = failure == null
            ? PeerTransferStatus.done
            : PeerTransferStatus.failed;
        await _database.update(
          'peer_transfers',
          {'status': status.name, 'message': failure},
          where: 'id = ?',
          whereArgs: [id],
        );
      });

  @override
  Future<List<PeerTransfer>> recent({int limit = 50}) => guardSqliteOperation(
    'Falha ao ler os downloads',
    () async {
      final rows = await _database.query(
        'peer_transfers',
        orderBy: 'id DESC',
        limit: limit,
      );
      return [
        for (final row in rows)
          PeerTransfer(
            id: row['id']! as int,
            title: row['title']! as String,
            startedAtEpochMs: row['started_at_epoch_ms']! as int,
            status: PeerTransferStatus.values.byName(row['status']! as String),
            message: row['message'] as String?,
          ),
      ];
    },
  );

  @override
  Future<void> recoverInterrupted() =>
      guardSqliteOperation('Falha ao recuperar os downloads', () async {
        await _database.update(
          'peer_transfers',
          {
            'status': PeerTransferStatus.failed.name,
            'message': 'O app foi encerrado durante o download.',
          },
          where: 'status = ?',
          whereArgs: [PeerTransferStatus.running.name],
        );
      });
}
