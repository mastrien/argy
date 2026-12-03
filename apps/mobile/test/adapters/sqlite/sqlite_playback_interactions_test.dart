import 'package:argy/adapters/sqlite/argy_sqlite_schema.dart';
import 'package:argy/adapters/sqlite/sqlite_media_library.dart';
import 'package:argy/adapters/sqlite/sqlite_playback_interactions.dart';
import 'package:argy/domain/media/audio_output_format.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:argy/domain/playback/playback_interaction_event.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../support/open_test_database.dart';

PlaybackInteractionEvent _event({
  required int epochMs,
  PlaybackInteractionType type = PlaybackInteractionType.userStarted,
  String mediaId = 'm1',
  int positionSeconds = 0,
  int listenedMs = 0,
  double completionRatio = 0,
  bool shuffleEnabled = false,
  String? playlistId,
  String? playlistName,
  String? previousMediaId,
}) => PlaybackInteractionEvent(
  occurredAtEpochMs: epochMs,
  localHour: 19,
  localWeekday: 4,
  eventType: type,
  mediaId: mediaId,
  title: 'Música $mediaId',
  author: 'Banda',
  sourceProvider: MediaSourceProvider.youtube,
  category: MediaCategory.music,
  durationSeconds: 200,
  positionSeconds: positionSeconds,
  listenedMs: listenedMs,
  completionRatio: completionRatio,
  shuffleEnabled: shuffleEnabled,
  playlistId: playlistId,
  playlistName: playlistName,
  previousMediaId: previousMediaId,
);

void main() {
  late Database database;
  late SqlitePlaybackInteractions store;

  setUp(() async {
    database = await openInMemoryArgyDatabase();
    store = SqlitePlaybackInteractions(database);
  });
  tearDown(() => database.close());

  test(
    'persiste todos os metadados e lê do mais recente para o antigo',
    () async {
      await store.recordEvent(
        _event(
          epochMs: 1000,
          type: PlaybackInteractionType.queuedPlayNext,
          mediaId: 'm1',
          shuffleEnabled: true,
          playlistId: 'pl-1',
          playlistName: 'Favoritas',
        ),
      );
      await store.recordEvent(
        _event(
          epochMs: 2000,
          type: PlaybackInteractionType.skippedNext,
          mediaId: 'm1',
          positionSeconds: 196,
          listenedMs: 185000,
          completionRatio: 0.98,
          previousMediaId: 'm0',
        ),
      );

      final events = await store.listEvents();

      expect(await store.countEvents(), 2);
      expect(events, hasLength(2));
      expect(events.first.eventType, PlaybackInteractionType.skippedNext);
      expect(events.first.positionSeconds, 196);
      expect(events.first.listenedMs, 185000);
      expect(events.first.completionRatio, closeTo(0.98, 0.0001));
      expect(events.first.previousMediaId, 'm0');
      expect(events.first.localHour, 19);
      expect(events.first.localWeekday, 4);
      expect(events.last.shuffleEnabled, isTrue);
      expect(
        (events.last.playlistId, events.last.playlistName),
        ('pl-1', 'Favoritas'),
      );
    },
  );

  test('filtra por janela temporal e limite para decaimento futuro', () async {
    await store.recordEvent(_event(epochMs: 1000, mediaId: 'm1'));
    await store.recordEvent(_event(epochMs: 2000, mediaId: 'm2'));
    await store.recordEvent(_event(epochMs: 3000, mediaId: 'm3'));

    final since = await store.listEvents(sinceEpochMs: 2000);
    final limited = await store.listEvents(limit: 1);

    expect(since.map((e) => e.mediaId), ['m3', 'm2']);
    expect(limited.map((e) => e.mediaId), ['m3']);
  });

  test('sobrevive à exclusão da mídia e migra banco legado', () async {
    final media = SqliteMediaLibrary(database);
    await media.insertMediaItem(
      const NewMediaItemRecord(
        id: 'm1',
        title: 'Faixa',
        author: 'Autor',
        sourceUrl: 'https://youtu.be/m1',
        sourceProvider: MediaSourceProvider.youtube,
        durationSeconds: 200,
        audioFormat: AudioOutputFormat.mp3,
        bitrateKbps: 320,
        filePath: '/music/m1.mp3',
        createdAtEpochMs: 1,
      ),
    );
    await store.recordEvent(_event(epochMs: 5000, mediaId: 'm1'));
    await media.deleteMediaItem('m1');

    expect(await store.countEvents(), 1);
    expect((await store.listEvents()).single.occurredAtEpochMs, 5000);

    await database.execute('DROP TABLE playback_events');
    await initializeArgySqliteSchema(database);
    await store.recordEvent(_event(epochMs: 6000, mediaId: 'm1'));
    await initializeArgySqliteSchema(database);

    expect(await store.countEvents(), 1);
    expect((await store.listEvents()).single.occurredAtEpochMs, 6000);
  });
}
