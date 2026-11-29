import '../domain/media/media_category.dart';
import '../domain/media/media_item.dart';

/// Falhas de armazenamento são lançadas como `ArgyPersistenceError`;
/// registros inexistentes como `ArgyNotFoundError`.
abstract interface class MediaLibraryPort {
  Future<MediaItem> insertMediaItem(NewMediaItemRecord record);

  Future<List<MediaItem>> listMediaItems(MediaLibraryFilter filter);

  /// Marca a categoria como manual: reindexações nunca a sobrescrevem.
  Future<MediaItem> updateMediaCategory(String mediaId, MediaCategory category);

  Future<void> deleteMediaItem(String mediaId);

  /// Grava `last_position_seconds` limitado a `[0, duration_seconds]`.
  Future<MediaItem> updatePlaybackPosition(String mediaId, int positionSeconds);
}
