import 'sync_library.dart';

/// O que um dos lados precisa fazer. Nada aqui apaga um arquivo de áudio.
final class SyncSideChanges {
  /// Entradas sem áudio a criar.
  final List<SyncTrack> newTracks = [];
  final List<SyncTrack> updatedTracks = [];

  /// Entradas sem áudio que perderam o par.
  final List<String> removedEntryIds = [];
  final List<SyncPlaylist> savedPlaylists = [];
  final List<String> removedPlaylistIds = [];

  bool get isEmpty =>
      newTracks.isEmpty &&
      updatedTracks.isEmpty &&
      removedEntryIds.isEmpty &&
      savedPlaylists.isEmpty &&
      removedPlaylistIds.isEmpty;
}
