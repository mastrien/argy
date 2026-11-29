import '../domain/media/media_item.dart';
import '../domain/media/playlist_summary.dart';

abstract interface class PlaylistLibraryPort {
  Future<PlaylistSummary> createPlaylist(
    String playlistId,
    String name,
    int createdAtEpochMs,
  );

  Future<List<PlaylistSummary>> listPlaylists();

  Future<void> deletePlaylist(String playlistId);

  Future<void> addTrackToPlaylist(String playlistId, String mediaId);

  Future<void> removeTrackFromPlaylist(String playlistId, String mediaId);

  Future<List<MediaItem>> listPlaylistTracks(String playlistId);
}
