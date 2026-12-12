import 'package:argy/adapters/sqlite/sqlite_media_library.dart';
import 'package:argy/adapters/sqlite/sqlite_playlist_library.dart';
import 'package:argy/adapters/sqlite/sqlite_sync_library.dart';
import 'package:argy/domain/sync/sync_side_changes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../domain/sync/sync_test_support.dart';
import '../../support/entry_test_data.dart';
import '../../support/open_test_database.dart';

void main() {
  late Database database;
  late SqliteSyncLibrary sync;
  late SqliteMediaLibrary media;
  late SqlitePlaylistLibrary playlists;

  setUp(() async {
    database = await openInMemoryArgyDatabase();
    sync = SqliteSyncLibrary(database);
    media = SqliteMediaLibrary(database);
    playlists = SqlitePlaylistLibrary(database);
    await media.insertMediaItem(entryRecord('cel', filePath: '/a.mp3'));
    await playlists.createPlaylist('p', 'Viagem', 1);
    await playlists.addTrackToPlaylist('p', 'cel');
  });
  tearDown(() => database.close());

  Future<void> addEvent() => database.insert('playback_events', {
    'occurred_at_epoch_ms': 77,
    'local_hour': 1,
    'local_weekday': 1,
    'event_type': 'play',
    'media_id': 'cel',
    'title': 't',
    'author': 'a',
    'source_provider': 'youtube',
    'category': 'music',
    'duration_seconds': 1,
    'position_seconds': 0,
    'previous_media_id': 'cel',
  });

  test('lê faixas, playlists e quando cada uma foi ouvida', () async {
    await addEvent();

    final read = await sync.read();

    final item = read.tracks.single;
    expect(
      (item.id, item.hasAudio, item.lastPlayedAtEpochMs),
      ('cel', true, 77),
    );
    expect(read.playlists.single.trackIds, ['cel']);
  });

  test('trocar o id leva playlists e histórico junto', () async {
    await addEvent();

    await sync.apply({'cel': 'pc'}, SyncSideChanges());

    final read = await sync.read();
    expect(read.tracks.single.id, 'pc');
    expect(read.playlists.single.trackIds, ['pc']);
    final event = (await database.query('playback_events')).single;
    expect((event['media_id'], event['previous_media_id']), ('pc', 'pc'));
  });

  test('escutas dos dois ids no mesmo dia são somadas', () async {
    Future<void> listened(String day, String id, int ms) =>
        database.insert('listening_daily', {
          'day': day,
          'media_id': id,
          'title': 't',
          'author': 'a',
          'source_provider': 'youtube',
          'category': 'podcast',
          'listened_ms': ms,
        });
    // 'pc' é o registro apagado, cujo histórico ficou.
    await listened('2026-12-12', 'cel', 30);
    await listened('2026-12-12', 'pc', 70);
    await listened('2026-12-11', 'cel', 5);
    await listened('2026-12-10', 'pc', 9);

    await sync.apply({'cel': 'pc'}, SyncSideChanges());

    final rows = await database.query('listening_daily', orderBy: 'day');
    expect(
      [
        for (final row in rows)
          (row['day'], row['media_id'], row['listened_ms']),
      ],
      [
        ('2026-12-10', 'pc', 9),
        ('2026-12-11', 'pc', 5),
        ('2026-12-12', 'pc', 100),
      ],
    );
  });

  test('o download concluído passa a apontar para o id novo', () async {
    await database.insert('download_jobs', {
      'id': 'dl',
      'source_url': 'u',
      'source_provider': 'youtube',
      'title': 't',
      'author': 'a',
      'audio_format': 'mp3',
      'bitrate_kbps': 320,
      'stage': 'completed',
      'status_message': 'ok',
      'result_media_id': 'cel',
      'created_at_epoch_ms': 1,
      'updated_at_epoch_ms': 1,
    });

    await sync.apply({'cel': 'pc'}, SyncSideChanges());

    final job = (await database.query('download_jobs')).single;
    expect(job['result_media_id'], 'pc');
  });

  test('cria entradas, atualiza e grava playlists', () async {
    final changes = SyncSideChanges()
      ..newTracks.add(track('nova', title: 'Do PC', audio: false))
      ..updatedTracks.add(track('cel', title: 'Renomeada', start: 4))
      ..savedPlaylists.addAll([
        list('p', ['nova', 'sumiu', 'cel'], name: 'Outra'),
        list('q', ['nova']),
      ]);

    await sync.apply(const {}, changes);
    await sync.apply(const {}, changes);

    final read = await sync.read();
    final tracks = {for (final item in read.tracks) item.id: item};
    expect(tracks['nova']?.hasAudio, isFalse);
    expect(tracks['cel']?.title, 'Renomeada');
    expect(tracks['cel']?.playbackStartSeconds, 4);
    expect(tracks['cel']?.hasAudio, isTrue);
    final lists = {for (final item in read.playlists) item.id: item};
    expect(lists['p']?.name, 'Outra');
    expect(lists['p']?.trackIds, ['nova', 'cel']);
    expect(lists['q']?.trackIds, ['nova']);
  });

  test('só remove entradas sem áudio, e playlists pedidas', () async {
    await media.insertMediaItem(entryRecord('vazia', url: 'u2'));
    final changes = SyncSideChanges()
      ..removedEntryIds.addAll(['cel', 'vazia'])
      ..removedPlaylistIds.add('p');

    await sync.apply(const {}, changes);

    final read = await sync.read();
    expect(read.tracks.map((item) => item.id), ['cel']);
    expect(read.playlists, isEmpty);
  });

  test('uma falha no meio não deixa metade aplicada', () async {
    await database.execute(
      'CREATE TRIGGER falha BEFORE INSERT ON playlists '
      "BEGIN SELECT RAISE(ABORT, 'disco'); END",
    );
    final changes = SyncSideChanges()
      ..updatedTracks.add(track('cel', title: 'Novo'))
      ..savedPlaylists.add(list('q', ['cel']));

    await expectLater(sync.apply({'cel': 'pc'}, changes), throwsA(anything));

    final read = await sync.read();
    expect(read.tracks.single.id, 'cel');
    expect(read.tracks.single.title, 'Meu nome');
  });
}
