import '../argy_error.dart';
import 'media_category.dart';
import 'media_item.dart';

/// Em podcasts o campo `author` é apresentado como "Coleção"; é o mesmo dado.
String authorFieldLabel(MediaCategory category) => switch (category) {
  MediaCategory.music => 'Autor',
  MediaCategory.podcast => 'Coleção',
};

final class MediaMetadataEdit {
  const MediaMetadataEdit._(
    this.title,
    this.author,
    this.playbackStartSeconds,
    this.playbackEndSeconds,
  );

  /// Remove espaços das pontas e quebras de linha, que não cabem numa tag.
  factory MediaMetadataEdit({
    required String title,
    required String author,
    int playbackStartSeconds = 0,
    int? playbackEndSeconds,
  }) {
    final cleanTitle = _singleLine(title);
    if (cleanTitle.isEmpty) {
      throw const ArgyInvalidInputError('O título não pode ficar vazio.');
    }
    return MediaMetadataEdit._(
      cleanTitle,
      _singleLine(author),
      playbackStartSeconds,
      playbackEndSeconds,
    );
  }

  final String title;
  final String author;
  final int playbackStartSeconds;
  final int? playbackEndSeconds;

  bool hasAudioTagChangesFor(MediaItem item) =>
      title != item.title || author != item.author;

  static String _singleLine(String raw) =>
      raw.replaceAll(RegExp(r'[\r\n\t\u0000]+'), ' ').trim();
}

/// Arquivo escondido na mesma pasta: o `rename` final não troca de volume, o
/// indexador de mídia do Android o ignora, e a extensão diz o formato ao ffmpeg.
String retagTempPathFor(String audioPath) {
  final slash = audioPath.lastIndexOf('/');
  final directory = audioPath.substring(0, slash + 1);
  return '$directory.argy-retag-${audioPath.substring(slash + 1)}';
}
