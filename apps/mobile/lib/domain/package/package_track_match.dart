import '../media/media_item.dart';
import 'music_package_manifest.dart';

/// Aviso de "já está na biblioteca". Uma entrada sem áudio não conta: importar
/// é justamente o que falta.
bool isAlreadyInLibrary(MediaItem item, PackageTrack track) {
  if (!item.hasLocalAudio) return false;
  if (track.audioHash != null &&
      item.audioHash != null &&
      item.audioHash == track.audioHash) {
    return true;
  }
  final sameSource =
      track.sourceUrl.isNotEmpty &&
      item.sourceUrl == track.sourceUrl &&
      item.sourceProvider == track.sourceProvider;
  if (sameSource) return true;
  return item.title.toLowerCase() == track.title.toLowerCase() &&
      item.author.toLowerCase() == track.author.toLowerCase() &&
      (item.durationSeconds - track.durationSeconds).abs() <= 1;
}
