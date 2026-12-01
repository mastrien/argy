import 'package:argy/adapters/sqlite/argy_sqlite_schema.dart';
import 'package:argy/adapters/sqlite/sqlite_listening_stats.dart';
import 'package:argy/adapters/sqlite/sqlite_media_library.dart';
import 'package:argy/domain/media/audio_output_format.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:argy/domain/stats/listening_record.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../support/open_test_database.dart';

ListeningRecord _record(
  String day,
  String mediaId,
  int ms, {
  String title = 'Faixa',
  MediaSourceProvider provider = MediaSourceProvider.youtube,
  MediaCategory category = MediaCategory.music,
}) => ListeningRecord(
  day: day,
  mediaId: mediaId,
  title: title,
  author: 'Autor',
  provider: provider,
  category: category,
  listenedMs: ms,
);

void main() {
  late Database database;
  late SqliteListeningStats stats;

  setUp(() async {
    database = await openInMemoryArgyDatabase();
    stats = SqliteListeningStats(database);
  });
  tearDown(() => database.close());

  test('soma no mesmo dia e faixa e guarda os dados mais recentes', () async {
    await stats.addListening(_record('2026-12-01', 'a', 1000, title: 'Antigo'));
    await stats.addListening(
      _record(
        '2026-12-01',
        'a',
        2500,
        title: 'Novo',
        provider: MediaSourceProvider.googleDrive,
        category: MediaCategory.podcast,
      ),
    );

    final rows = await stats.listFrom(null);

    expect(rows, hasLength(1));
    expect(rows.single.listenedMs, 3500);
    expect(rows.single.title, 'Novo');
    expect(rows.single.provider, MediaSourceProvider.googleDrive);
    expect(rows.single.category, MediaCategory.podcast);
  });

  test('dias e faixas diferentes ficam em linhas separadas', () async {
    await stats.addListening(_record('2026-12-01', 'a', 1));
    await stats.addListening(_record('2026-12-02', 'a', 2));
    await stats.addListening(_record('2026-12-01', 'b', 3));

    final rows = await stats.listFrom(null);

    expect(rows.map((r) => (r.day, r.mediaId, r.listenedMs)), [
      ('2026-12-01', 'a', 1),
      ('2026-12-01', 'b', 3),
      ('2026-12-02', 'a', 2),
    ]);
  });

  test('listar a partir de um dia inclui o próprio dia', () async {
    for (final day in ['2026-11-29', '2026-11-30', '2026-12-01']) {
      await stats.addListening(_record(day, 'a', 1));
    }

    final rows = await stats.listFrom('2026-11-30');

    expect(rows.map((r) => r.day), ['2026-11-30', '2026-12-01']);
  });

  test('apagar a mídia não apaga o tempo já ouvido', () async {
    final media = SqliteMediaLibrary(database);
    await media.insertMediaItem(
      const NewMediaItemRecord(
        id: 'a',
        title: 'Faixa',
        author: 'Autor',
        sourceUrl: 'https://youtu.be/a',
        sourceProvider: MediaSourceProvider.youtube,
        durationSeconds: 100,
        audioFormat: AudioOutputFormat.mp3,
        bitrateKbps: 192,
        filePath: '/music/a.mp3',
        createdAtEpochMs: 1,
      ),
    );
    await stats.addListening(_record('2026-12-01', 'a', 5000));

    await media.deleteMediaItem('a');

    expect((await stats.listFrom(null)).single.listenedMs, 5000);
  });

  test('limpar remove tudo', () async {
    await stats.addListening(_record('2026-12-01', 'a', 1));

    await stats.clear();

    expect(await stats.listFrom(null), isEmpty);
  });

  test('o esquema é aplicado de novo sem perder o que já existe', () async {
    await stats.addListening(_record('2026-12-01', 'a', 7));

    await initializeArgySqliteSchema(database);

    expect((await stats.listFrom(null)).single.listenedMs, 7);
  });
}
