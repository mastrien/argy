import '../domain/media/media_category.dart';
import '../domain/media/media_item.dart';
import '../domain/media/media_playback_padding.dart';

/// Falhas de armazenamento são lançadas como `ArgyPersistenceError`;
/// registros inexistentes como `ArgyNotFoundError`.
abstract interface class MediaLibraryPort {
  Future<MediaItem> insertMediaItem(NewMediaItemRecord record);

  Future<List<MediaItem>> listMediaItems(MediaLibraryFilter filter);

  /// Devolve a faixa mais antiga com o mesmo hash de stream de áudio.
  Future<MediaItem?> findByAudioHash(String audioHash);

  Future<MediaItem> updateAudioHash(String mediaId, String audioHash);

  /// Marca a categoria como manual: reindexações nunca a sobrescrevem.
  Future<MediaItem> updateMediaCategory(String mediaId, MediaCategory category);

  /// Título, autor e, opcionalmente, padding de reprodução; capa, origem e
  /// caminho do arquivo continuam os mesmos.
  Future<MediaItem> updateMediaMetadata(
    String mediaId, {
    required String title,
    required String author,
    MediaPlaybackPadding? playbackPadding,
  });

  Future<void> deleteMediaItem(String mediaId);

  /// Grava `last_position_seconds` limitado a `[0, duration_seconds]`.
  Future<MediaItem> updatePlaybackPosition(String mediaId, int positionSeconds);
}
