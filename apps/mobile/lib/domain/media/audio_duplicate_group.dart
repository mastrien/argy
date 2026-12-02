import 'media_item.dart';

/// Escolhe a cópia que fica por padrão: mais antiga primeiro, depois quem tem
/// capa salva e, por fim, ordem de identificador.
MediaItem selectCanonicalMediaItem(List<MediaItem> group) {
  if (group.isEmpty) {
    throw ArgumentError.value(group, 'group', 'Grupo não pode ser vazio.');
  }
  final sorted = [...group]..sort(_compareCanonicalPriority);
  return sorted.first;
}

int _compareCanonicalPriority(MediaItem a, MediaItem b) {
  final byCreated = a.createdAtEpochMs.compareTo(b.createdAtEpochMs);
  if (byCreated != 0) return byCreated;
  final aHasCover = a.coverArtPath != null ? 0 : 1;
  final bHasCover = b.coverArtPath != null ? 0 : 1;
  final byCover = aHasCover.compareTo(bHasCover);
  if (byCover != 0) return byCover;
  return a.id.compareTo(b.id);
}

final class AudioDuplicateGroup {
  const AudioDuplicateGroup({
    required this.audioHash,
    required this.items,
    required this.kept,
    required this.reclaimableBytes,
  });

  final String audioHash;
  final List<MediaItem> items;
  final MediaItem kept;
  final int reclaimableBytes;
}

final class AudioDeduplicationScanResult {
  const AudioDeduplicationScanResult({
    required this.totalItems,
    required this.hashedNewCount,
    required this.unreadableCount,
    required this.groups,
  });

  final int totalItems;
  final int hashedNewCount;
  final int unreadableCount;
  final List<AudioDuplicateGroup> groups;

  int get duplicateItemCount =>
      groups.fold(0, (sum, group) => sum + group.items.length - 1);

  int get totalReclaimableBytes =>
      groups.fold(0, (sum, group) => sum + group.reclaimableBytes);
}

final class AudioDeduplicationCleanupResult {
  const AudioDeduplicationCleanupResult({
    required this.removedCount,
    required this.freedBytes,
    required this.failedTitles,
  });

  final int removedCount;
  final int freedBytes;
  final List<String> failedTitles;
}
