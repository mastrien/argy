import '../argy_error.dart';
import 'media_duration_label.dart';
import 'media_item.dart';

final class MediaPlaybackPadding {
  const MediaPlaybackPadding({this.startSeconds = 0, this.endSeconds});

  final int startSeconds;
  final int? endSeconds;
}

enum TrackPaddingAction { none, seekToStart, seekToEnd, completeAtEnd }

final RegExp _secondsOnly = RegExp(r'^\d+$');
final RegExp _minutesSeconds = RegExp(r'^\d+:[0-5]\d$');
final RegExp _hoursMinutesSeconds = RegExp(r'^\d+:[0-5]\d:[0-5]\d$');

int? parsePlaybackTimestampSeconds(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  if (_secondsOnly.hasMatch(trimmed)) {
    return _parseIntPart(trimmed);
  }
  if (_minutesSeconds.hasMatch(trimmed)) {
    final parts = trimmed.split(':');
    return _parseIntPart(parts[0]) * 60 + _parseIntPart(parts[1]);
  }
  if (_hoursMinutesSeconds.hasMatch(trimmed)) {
    final parts = trimmed.split(':');
    return _parseIntPart(parts[0]) * 3600 +
        _parseIntPart(parts[1]) * 60 +
        _parseIntPart(parts[2]);
  }
  throw const ArgyInvalidInputError(
    'Use segundos (ex.: 10) ou mm:ss (ex.: 3:22).',
  );
}

int _parseIntPart(String raw) {
  final parsed = int.tryParse(raw);
  if (parsed == null || parsed < 0) {
    throw const ArgyInvalidInputError(
      'Use segundos (ex.: 10) ou mm:ss (ex.: 3:22).',
    );
  }
  return parsed;
}

String formatPlaybackPaddingField(int? seconds) =>
    seconds == null ? '' : formatMediaDurationLabel(seconds);

MediaPlaybackPadding validateMediaPlaybackPadding({
  required int startSeconds,
  required int? endSeconds,
  required int durationSeconds,
}) {
  if (startSeconds < 0) {
    throw const ArgyInvalidInputError('O início não pode ser negativo.');
  }
  if (durationSeconds > 0 && startSeconds >= durationSeconds) {
    throw ArgyInvalidInputError(
      'O início deve ser menor que a duração '
      '(${formatMediaDurationLabel(durationSeconds)}).',
    );
  }
  if (endSeconds != null) {
    if (endSeconds <= startSeconds) {
      throw const ArgyInvalidInputError('O fim deve ser maior que o início.');
    }
    if (durationSeconds > 0 && endSeconds > durationSeconds) {
      throw ArgyInvalidInputError(
        'O fim não pode passar da duração '
        '(${formatMediaDurationLabel(durationSeconds)}).',
      );
    }
  }
  final normalizedEnd =
      endSeconds != null && durationSeconds > 0 && endSeconds == durationSeconds
      ? null
      : endSeconds;
  return MediaPlaybackPadding(
    startSeconds: startSeconds,
    endSeconds: normalizedEnd,
  );
}

int effectivePlaybackStartSeconds(MediaItem item) {
  final start = item.playbackStartSeconds;
  if (start <= 0) return 0;
  if (item.durationSeconds > 0 && start >= item.durationSeconds) return 0;
  return start;
}

int effectivePlaybackEndSeconds(MediaItem item) {
  final start = effectivePlaybackStartSeconds(item);
  final rawEnd = item.playbackEndSeconds;
  final duration = item.durationSeconds > 0 ? item.durationSeconds : 0;
  if (rawEnd == null || rawEnd <= start) return duration;
  if (duration > 0 && rawEnd > duration) return duration;
  return rawEnd;
}

bool hasCustomPlaybackEnd(MediaItem item) {
  final start = effectivePlaybackStartSeconds(item);
  final end = item.playbackEndSeconds;
  if (end == null || end <= start) return false;
  return item.durationSeconds <= 0 || end < item.durationSeconds;
}

int clampTrackPlaybackPositionSeconds(MediaItem item, int positionSeconds) {
  final start = effectivePlaybackStartSeconds(item);
  final end = effectivePlaybackEndSeconds(item);
  final nonNegative = positionSeconds < start ? start : positionSeconds;
  if (end <= 0) return nonNegative;
  return nonNegative > end ? end : nonNegative;
}

({TrackPaddingAction action, int positionSeconds})
resolveLivePaddingAdjustment({
  required MediaItem track,
  required int currentPositionSeconds,
  required bool isPlaying,
}) {
  final start = effectivePlaybackStartSeconds(track);
  if (currentPositionSeconds < start) {
    return (action: TrackPaddingAction.seekToStart, positionSeconds: start);
  }
  if (hasCustomPlaybackEnd(track)) {
    final end = effectivePlaybackEndSeconds(track);
    if (currentPositionSeconds >= end) {
      return (
        action: isPlaying
            ? TrackPaddingAction.completeAtEnd
            : TrackPaddingAction.seekToEnd,
        positionSeconds: end,
      );
    }
  }
  return (
    action: TrackPaddingAction.none,
    positionSeconds: currentPositionSeconds,
  );
}

bool shouldRestartTrackOnResume({
  required MediaItem track,
  required int positionSeconds,
  required bool wasCompleted,
}) =>
    wasCompleted ||
    (hasCustomPlaybackEnd(track) &&
        positionSeconds >= effectivePlaybackEndSeconds(track));

bool didTrackTagsChange(MediaItem? before, MediaItem after) =>
    before != null &&
    (before.title != after.title || before.author != after.author);
