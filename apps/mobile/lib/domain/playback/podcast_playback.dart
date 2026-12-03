import '../media/media_category.dart';
import '../media/media_item.dart';
import '../media/media_playback_padding.dart';

const List<double> podcastPlaybackRates = [1, 1.25, 1.5, 1.75, 2];
const double musicPlaybackRate = 1;
const List<int> playbackSkipSeconds = [-30, -15, 15, 30];

bool isSupportedPodcastPlaybackRate(double value) =>
    podcastPlaybackRates.contains(value);

double playbackRateFor(MediaCategory category, double chosenPodcastRate) =>
    category == MediaCategory.podcast ? chosenPodcastRate : musicPlaybackRate;

/// Música recomeça do início configurado; podcast retoma dentro da janela útil.
int resolveInitialResumeSeconds(MediaItem item) {
  final start = effectivePlaybackStartSeconds(item);
  final end = effectivePlaybackEndSeconds(item);
  if (item.category != MediaCategory.podcast) return start;
  final saved = item.lastPositionSeconds < start
      ? start
      : item.lastPositionSeconds;
  if (end > 0 && saved >= end) return start;
  return saved;
}

int clampPlaybackPositionSeconds(int positionSeconds, int durationSeconds) {
  final nonNegative = positionSeconds < 0 ? 0 : positionSeconds;
  if (durationSeconds <= 0) return nonNegative;
  return nonNegative > durationSeconds ? durationSeconds : nonNegative;
}

int computeSkippedPositionSeconds(
  int currentSeconds,
  int deltaSeconds,
  int durationSeconds,
) => clampPlaybackPositionSeconds(
  currentSeconds + deltaSeconds,
  durationSeconds,
);
