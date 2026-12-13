import '../media/media_item.dart';
import 'sync_library.dart';

/// As músicas que um aparelho tem e o outro não.
final class PeerDifference {
  const PeerDifference({
    this.onlyOnComputer = const [],
    this.onlyHere = const [],
    this.unsyncedCount = 0,
  });

  /// Entradas daqui cujo áudio o computador tem.
  final List<SyncTrack> onlyOnComputer;

  /// Faixas daqui que no computador são entradas sem áudio.
  final List<MediaItem> onlyHere;

  /// Faixas de um lado que o outro ainda nem conhece.
  final int unsyncedCount;
}

/// Compara por `id`: depois de sincronizar, a mesma música tem o mesmo nos dois.
PeerDifference comparePeerLibraries(
  List<MediaItem> phone,
  List<SyncTrack> computer,
) {
  final here = {for (final item in phone) item.id: item};
  final there = {for (final track in computer) track.id: track};
  return PeerDifference(
    onlyOnComputer: [
      for (final track in computer)
        if (track.hasAudio && here[track.id]?.hasLocalAudio == false) track,
    ]..sort((a, b) => _byTitle(a.title, b.title)),
    onlyHere: [
      for (final item in phone)
        if (item.hasLocalAudio && there[item.id]?.hasAudio == false) item,
    ]..sort((a, b) => _byTitle(a.title, b.title)),
    unsyncedCount:
        here.keys.where((id) => !there.containsKey(id)).length +
        there.keys.where((id) => !here.containsKey(id)).length,
  );
}

int _byTitle(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());
