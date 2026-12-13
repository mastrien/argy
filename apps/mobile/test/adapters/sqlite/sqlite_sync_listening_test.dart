import 'package:argy/adapters/sqlite/sqlite_listening_stats.dart';
import 'package:argy/adapters/sqlite/sqlite_sync_listening.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:argy/domain/stats/listening_record.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../support/open_test_database.dart';

ListeningRecord _record(String day, String mediaId, int ms) => ListeningRecord(
  day: day,
  mediaId: mediaId,
  title: 'T',
  author: 'A',
  provider: MediaSourceProvider.youtube,
  category: MediaCategory.music,
  listenedMs: ms,
);

void main() {
  late Database database;
  late SqliteSyncListening listening;
  late SqliteListeningStats stats;

  setUp(() async {
    database = await openInMemoryArgyDatabase();
    listening = SqliteSyncListening(database);
    stats = SqliteListeningStats(database);
  });

  tearDown(() => database.close());

  Future<int> total([String? firstDay]) async => (await stats.listFrom(
    firstDay,
  )).fold<int>(0, (sum, record) => sum + record.listenedMs);

  test('o identificador do aparelho não muda', () async {
    final first = await listening.deviceId();

    expect(first, matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(await SqliteSyncListening(database).deviceId(), first);
  });

  test('as telas somam os dois sem repetir a cada sincronização', () async {
    await stats.addListening(_record('2026-12-01', 'm1', 100));

    await listening.replacePeer('pc', [_record('2026-12-01', 'm1', 40)]);
    await listening.replacePeer('pc', [_record('2026-12-01', 'm1', 40)]);

    expect(await total(), 140);
    expect(await total('2026-12-02'), 0);
    final own = await listening.ownRecords();
    expect(own.single.listenedMs, 100);
  });

  test('trocar o de um par não mexe no de outro', () async {
    await listening.replacePeer('pc', [_record('2026-12-01', 'm1', 40)]);
    await listening.replacePeer('note', [_record('2026-12-01', 'm1', 7)]);

    await listening.replacePeer('pc', []);

    expect(await total(), 7);
  });

  test('apagar o histórico apaga também o do par', () async {
    await stats.addListening(_record('2026-12-01', 'm1', 100));
    await listening.replacePeer('pc', [_record('2026-12-01', 'm1', 40)]);

    await stats.clear();

    expect(await total(), 0);
  });
}
