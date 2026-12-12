import '../media/media_item.dart';
import 'playback_queue.dart';
import 'playback_queue_engine.dart';

/// A fila guarda cópias das faixas. Troca cada uma pela versão atual da
/// biblioteca, seguindo os `id` de [renames], e tira as que sumiram.
PlaybackQueue reconcileQueue(
  PlaybackQueue queue,
  Map<String, String> renames,
  List<MediaItem> library,
) {
  final byId = {for (final item in library) item.id: item};
  final tracks = <MediaItem>[];
  final gone = <String>[];
  for (final track in queue.tracks) {
    final current = byId[renames[track.id] ?? track.id];
    tracks.add(current ?? track);
    if (current == null) gone.add(track.id);
  }
  return gone.fold(queue.copyWith(tracks: tracks), removeTrackFromQueue);
}
