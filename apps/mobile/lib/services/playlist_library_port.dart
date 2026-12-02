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

  /// Acrescenta ao fim, na ordem recebida, ignorando as que já estão. É tudo ou
  /// nada: se uma faixa não existir, nenhuma é adicionada.
  Future<void> addTracksToPlaylist(String playlistId, List<String> mediaIds);

  Future<void> removeTrackFromPlaylist(String playlistId, String mediaId);

  /// Substitui referências de uma faixa removida pela faixa mantida, preservando
  /// a posição quando a mantida ainda não está na playlist.
  Future<void> replaceTrackInPlaylists(
    String removedMediaId,
    String keptMediaId,
  );

  Future<List<MediaItem>> listPlaylistTracks(String playlistId);
}
