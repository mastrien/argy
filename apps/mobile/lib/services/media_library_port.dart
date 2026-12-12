import '../domain/media/media_category.dart';
import '../domain/media/media_item.dart';
import '../domain/media/media_playback_padding.dart';

/// Falhas de armazenamento são lançadas como `ArgyPersistenceError`;
/// registros inexistentes como `ArgyNotFoundError`.
abstract interface class MediaLibraryPort {
  Future<MediaItem> insertMediaItem(NewMediaItemRecord record);

  Future<List<MediaItem>> listMediaItems(MediaLibraryFilter filter);

  /// Devolve a faixa mais antiga com o mesmo hash de stream de áudio e com o
  /// arquivo neste aparelho.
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

  /// Dá a uma entrada sem áudio o arquivo de [record]: `id`, título, autor,
  /// categoria, cortes e playlists continuam. `false` se ela já tem áudio.
  Future<bool> fillEmptyEntry(String mediaId, NewMediaItemRecord record);

  /// Desfaz o preenchimento; os arquivos são apagados por quem chama.
  Future<void> emptyEntry(String mediaId);

  /// Grava `last_position_seconds` limitado a `[0, duration_seconds]`.
  Future<MediaItem> updatePlaybackPosition(String mediaId, int positionSeconds);
}
