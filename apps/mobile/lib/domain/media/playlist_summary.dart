final class PlaylistSummary {
  const PlaylistSummary({
    required this.id,
    required this.name,
    required this.trackCount,
    required this.createdAtEpochMs,
  });

  final String id;
  final String name;
  final int trackCount;
  final int createdAtEpochMs;
}
