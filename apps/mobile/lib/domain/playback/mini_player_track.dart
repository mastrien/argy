import '../media/media_category.dart';

final class MiniPlayerTrack {
  const MiniPlayerTrack({
    required this.title,
    required this.author,
    required this.category,
    this.coverArtPath,
    this.isPlaying = false,
    this.badgeLabel,
    this.errorMessage,
  });

  final String title;
  final String author;
  final MediaCategory category;
  final String? coverArtPath;
  final bool isPlaying;
  final String? badgeLabel;
  final String? errorMessage;
}
