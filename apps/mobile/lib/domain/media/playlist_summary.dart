import 'media_category.dart';

final class PlaylistCoverTile {
  const PlaylistCoverTile({required this.category, this.coverArtPath});

  final MediaCategory category;
  final String? coverArtPath;
}

final class PlaylistSummary {
  const PlaylistSummary({
    required this.id,
    required this.name,
    required this.trackCount,
    required this.createdAtEpochMs,
    this.previewCovers = const [],
  });

  final String id;
  final String name;
  final int trackCount;
  final int createdAtEpochMs;
  final List<PlaylistCoverTile> previewCovers;
}
