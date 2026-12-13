import 'package:argy/adapters/sqlite/sqlite_peer_transfers.dart';
import 'package:argy/domain/sync/peer_transfer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../support/open_test_database.dart';

void main() {
  late Database database;
  late SqlitePeerTransfers history;

  setUp(() async {
    database = await openInMemoryArgyDatabase();
    history = SqlitePeerTransfers(database);
  });

  tearDown(() => database.close());

  test('guarda o resultado de cada download, o mais novo primeiro', () async {
    final first = await history.start('a', 'Primeira', 1);
    final second = await history.start('b', 'Segunda', 2);
    await history.finish(first);
    await history.finish(second, failure: 'sem rede');

    final recent = await history.recent();

    expect(recent.map((item) => (item.title, item.status, item.message)), [
      ('Segunda', PeerTransferStatus.failed, 'sem rede'),
      ('Primeira', PeerTransferStatus.done, null),
    ]);
    expect((await history.recent(limit: 1)).single.title, 'Segunda');
  });

  test('o que ficou pela metade vira falha, e só ele', () async {
    final done = await history.start('a', 'Pronta', 1);
    await history.finish(done);
    await history.start('b', 'Cortada', 2);

    await history.recoverInterrupted();

    final recent = await history.recent();
    expect(recent.map((item) => item.status), [
      PeerTransferStatus.failed,
      PeerTransferStatus.done,
    ]);
  });
}
