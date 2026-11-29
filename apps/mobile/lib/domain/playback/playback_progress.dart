double clampPlaybackPosition(double currentSeconds, double durationSeconds) {
  if (!durationSeconds.isFinite || durationSeconds <= 0) return 0;
  if (!currentSeconds.isFinite || currentSeconds <= 0) return 0;
  return currentSeconds < durationSeconds ? currentSeconds : durationSeconds;
}

String formatDurationTimestamp(double totalSeconds) {
  if (!totalSeconds.isFinite || totalSeconds <= 0) return '00:00';
  final whole = totalSeconds.floor();
  final hours = whole ~/ 3600;
  final minutes = ((whole % 3600) ~/ 60).toString().padLeft(2, '0');
  final seconds = (whole % 60).toString().padLeft(2, '0');
  if (hours > 0) return '$hours:$minutes:$seconds';
  return '$minutes:$seconds';
}

int clampProgressPercentage(double value) {
  if (!value.isFinite) return 0;
  return value.round().clamp(0, 100);
}
