import '../media/media_item.dart';
import 'playback_queue.dart';
import 'playback_queue_engine.dart';

/// A fila guarda cópias das faixas. Troca cada uma pela versão atual da
/// biblioteca, seguindo os `id` de [renames], e tira as que sumiram ou ficaram
/// sem áudio. A que está carregada no player continua como estava.
PlaybackQueue reconcileQueue(
  PlaybackQueue queue,
  Map<String, String> renames,
  List<MediaItem> library,
) {
  final byId = {for (final item in library) item.id: item};
  final tracks = <MediaItem>[];
  final gone = <String>[];
  final loadedId = queue.currentTrack?.id;
  for (final track in queue.tracks) {
    final current = byId[renames[track.id] ?? track.id];
    final isPlayable = current != null && current.hasLocalAudio;
    tracks.add(isPlayable ? current : track);
    // Apagada e de volta como entrada: o que já está carregado segue.
    final isKept = current != null && track.id == loadedId;
    if (!isPlayable && !isKept) gone.add(track.id);
  }
  return gone.fold(queue.copyWith(tracks: tracks), removeTrackFromQueue);
}
