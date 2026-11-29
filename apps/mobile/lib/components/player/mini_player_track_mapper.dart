import '../../domain/media/media_category.dart';
import '../../domain/playback/mini_player_track.dart';
import '../../domain/playback/podcast_playback.dart';
import '../../domain/media/media_duration_label.dart';
import 'playback_controller.dart';

MiniPlayerTrack? miniPlayerTrackFrom(PlaybackController playback) {
  final track = playback.currentTrack;
  if (track == null) return null;
  return MiniPlayerTrack(
    title: track.title,
    author: track.author,
    category: track.category,
    coverArtPath: track.coverArtPath,
    isPlaying: playback.isPlaying,
    badgeLabel: _badgeFor(playback),
    errorMessage: playback.errorMessage,
  );
}

String? _badgeFor(PlaybackController playback) {
  final track = playback.currentTrack!;
  final playlist = playback.queue.activePlaylistName;
  if (playlist != null) return 'Playlist: $playlist';
  final saved = resolveInitialResumeSeconds(track);
  if (track.category == MediaCategory.podcast && saved > 0) {
    return 'Retomado em ${formatMediaDurationLabel(saved)}';
  }
  return null;
}
