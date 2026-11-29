import '../media/media_category.dart';
import '../media/media_item.dart';

const List<double> podcastPlaybackRates = [1, 1.25, 1.5, 1.75, 2];
const double musicPlaybackRate = 1;
const List<int> playbackSkipSeconds = [-30, -15, 15, 30];

bool isSupportedPodcastPlaybackRate(double value) =>
    podcastPlaybackRates.contains(value);

double playbackRateFor(MediaCategory category, double chosenPodcastRate) =>
    category == MediaCategory.podcast ? chosenPodcastRate : musicPlaybackRate;

/// Música sempre recomeça do zero; podcast retoma, exceto se já terminou.
int resolveInitialResumeSeconds(MediaItem item) {
  if (item.category != MediaCategory.podcast) return 0;
  final saved = item.lastPositionSeconds < 0 ? 0 : item.lastPositionSeconds;
  if (item.durationSeconds > 0 && saved >= item.durationSeconds) return 0;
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
