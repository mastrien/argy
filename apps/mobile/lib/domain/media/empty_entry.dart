import '../downloads/download_source_detection.dart';
import 'media_item.dart';
import 'media_source_provider.dart';

const int _durationToleranceSeconds = 2;

/// A entrada sem áudio que esta música preencheria: pelo hash, senão pela
/// origem canônica e duração. Na dúvida, nenhuma.
MediaItem? findEmptyEntry(
  List<MediaItem> items, {
  required MediaSourceProvider sourceProvider,
  required String sourceUrl,
  required int durationSeconds,
  String? audioHash,
}) {
  final entries = [
    for (final item in items)
      if (!item.hasLocalAudio) item,
  ];
  if (audioHash != null) {
    final sameHash = [
      for (final item in entries)
        if (item.audioHash == audioHash) item,
    ];
    if (sameHash.length == 1) return sameHash.single;
  }
  final sameSource = [
    for (final item in entries)
      if (sourceUrl.isNotEmpty &&
          hasSameCanonicalSource(
            providerA: item.sourceProvider,
            urlA: item.sourceUrl,
            providerB: sourceProvider,
            urlB: sourceUrl,
          ) &&
          (item.durationSeconds - durationSeconds).abs() <=
              _durationToleranceSeconds)
        item,
  ];
  return sameSource.length == 1 ? sameSource.single : null;
}
