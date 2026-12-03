import 'package:sqflite/sqflite.dart';

import '../../domain/media/media_category.dart';
import '../../domain/media/media_source_provider.dart';
import '../../domain/playback/playback_interaction_event.dart';
import '../../services/playback_interaction_port.dart';
import 'sqlite_failure_translation.dart';

final class SqlitePlaybackInteractions implements PlaybackInteractionPort {
  const SqlitePlaybackInteractions(this._database);

  final Database _database;

  @override
  Future<void> recordEvent(PlaybackInteractionEvent event) =>
      guardSqliteOperation('Falha ao registrar evento de reprodução', () async {
        await _database.insert('playback_events', {
          'occurred_at_epoch_ms': event.occurredAtEpochMs,
          'local_hour': event.localHour,
          'local_weekday': event.localWeekday,
          'event_type': event.eventType.storedValue,
          'media_id': event.mediaId,
          'title': event.title,
          'author': event.author,
          'source_provider': event.sourceProvider.storedValue,
          'category': event.category.name,
          'duration_seconds': event.durationSeconds,
          'position_seconds': event.positionSeconds,
          'listened_ms': event.listenedMs,
          'completion_ratio': event.completionRatio,
          'shuffle_enabled': event.shuffleEnabled ? 1 : 0,
          'playlist_id': event.playlistId,
          'playlist_name': event.playlistName,
          'previous_media_id': event.previousMediaId,
        });
      });

  @override
  Future<List<PlaybackInteractionEvent>> listEvents({
    int? sinceEpochMs,
    int? limit,
  }) => guardSqliteOperation('Falha ao listar eventos de reprodução', () async {
    final rows = await _database.query(
      'playback_events',
      where: sinceEpochMs == null ? null : 'occurred_at_epoch_ms >= ?',
      whereArgs: sinceEpochMs == null ? null : [sinceEpochMs],
      orderBy: 'occurred_at_epoch_ms DESC, id DESC',
      limit: limit != null && limit > 0 ? limit : null,
    );
    return rows.map(_mapRow).toList(growable: false);
  });

  @override
  Future<int> countEvents() =>
      guardSqliteOperation('Falha ao contar eventos de reprodução', () async {
        final result = await _database.rawQuery(
          'SELECT COUNT(*) AS total FROM playback_events',
        );
        return (result.single['total'] as int?) ?? 0;
      });
}

PlaybackInteractionEvent _mapRow(Map<String, Object?> row) =>
    PlaybackInteractionEvent(
      id: row['id']! as int,
      occurredAtEpochMs: row['occurred_at_epoch_ms']! as int,
      localHour: row['local_hour']! as int,
      localWeekday: row['local_weekday']! as int,
      eventType: PlaybackInteractionType.parseStoredValue(
        row['event_type']! as String,
      ),
      mediaId: row['media_id']! as String,
      title: row['title']! as String,
      author: row['author']! as String,
      sourceProvider: MediaSourceProvider.parseStoredValue(
        row['source_provider']! as String,
      ),
      category: MediaCategory.parseStoredValue(row['category']! as String),
      durationSeconds: row['duration_seconds']! as int,
      positionSeconds: row['position_seconds']! as int,
      listenedMs: row['listened_ms']! as int,
      completionRatio: (row['completion_ratio']! as num).toDouble(),
      shuffleEnabled: (row['shuffle_enabled']! as int) == 1,
      playlistId: row['playlist_id'] as String?,
      playlistName: row['playlist_name'] as String?,
      previousMediaId: row['previous_media_id'] as String?,
    );
