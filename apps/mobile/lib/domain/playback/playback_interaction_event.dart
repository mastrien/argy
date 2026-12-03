import '../argy_error.dart';
import '../media/media_category.dart';
import '../media/media_source_provider.dart';

enum PlaybackInteractionType {
  userStarted('user_started'),
  queuedPlayNext('queued_play_next'),
  queuedEnd('queued_end'),
  autoAdvanced('auto_advanced'),
  skippedNext('skipped_next'),
  skippedPrevious('skipped_previous'),
  switchedTrack('switched_track'),
  removedFromQueue('removed_from_queue'),
  completed('completed');

  const PlaybackInteractionType(this.storedValue);

  final String storedValue;

  static PlaybackInteractionType parseStoredValue(String raw) {
    for (final value in values) {
      if (value.storedValue == raw) return value;
    }
    throw ArgyPersistenceError('Tipo de interação inválido: $raw');
  }
}

final class PlaybackInteractionEvent {
  const PlaybackInteractionEvent({
    required this.occurredAtEpochMs,
    required this.localHour,
    required this.localWeekday,
    required this.eventType,
    required this.mediaId,
    required this.title,
    required this.author,
    required this.sourceProvider,
    required this.category,
    required this.durationSeconds,
    required this.positionSeconds,
    required this.listenedMs,
    required this.completionRatio,
    required this.shuffleEnabled,
    this.id,
    this.playlistId,
    this.playlistName,
    this.previousMediaId,
  });

  final int? id;
  final int occurredAtEpochMs;
  final int localHour;
  final int localWeekday;
  final PlaybackInteractionType eventType;
  final String mediaId;
  final String title;
  final String author;
  final MediaSourceProvider sourceProvider;
  final MediaCategory category;
  final int durationSeconds;
  final int positionSeconds;
  final int listenedMs;
  final double completionRatio;
  final bool shuffleEnabled;
  final String? playlistId;
  final String? playlistName;
  final String? previousMediaId;
}

double computePlaybackCompletionRatio({
  required int positionSeconds,
  required int durationSeconds,
  int startSeconds = 0,
  int? endSeconds,
}) {
  final windowEnd = (endSeconds != null && endSeconds > startSeconds)
      ? endSeconds
      : durationSeconds;
  final effectiveSpan = windowEnd - startSeconds;
  if (effectiveSpan <= 0 || positionSeconds <= startSeconds) return 0;
  return ((positionSeconds - startSeconds) / effectiveSpan)
      .clamp(0, 1)
      .toDouble();
}
