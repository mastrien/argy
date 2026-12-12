import 'audio_output_format.dart';
import 'media_category.dart';
import 'media_source_provider.dart';

final class MediaItem {
  const MediaItem({
    required this.id,
    required this.title,
    required this.author,
    required this.sourceUrl,
    required this.sourceProvider,
    required this.durationSeconds,
    required this.category,
    required this.isCategoryManual,
    required this.audioFormat,
    required this.bitrateKbps,
    required this.filePath,
    required this.lastPositionSeconds,
    required this.createdAtEpochMs,
    this.coverArtPath,
    this.audioHash,
    this.playbackStartSeconds = 0,
    this.playbackEndSeconds,
  });

  final String id;
  final String title;
  final String author;
  final String sourceUrl;
  final MediaSourceProvider sourceProvider;
  final int durationSeconds;
  final MediaCategory category;
  final bool isCategoryManual;
  final AudioOutputFormat audioFormat;
  final int bitrateKbps;
  final String filePath;
  final String? coverArtPath;
  final String? audioHash;
  final int playbackStartSeconds;
  final int? playbackEndSeconds;
  final int lastPositionSeconds;
  final int createdAtEpochMs;

  /// Entradas vindas da sincronização podem não ter o arquivo neste aparelho.
  bool get hasLocalAudio => filePath.isNotEmpty;
}

final class NewMediaItemRecord {
  const NewMediaItemRecord({
    required this.id,
    required this.title,
    required this.author,
    required this.sourceUrl,
    required this.sourceProvider,
    required this.durationSeconds,
    required this.audioFormat,
    required this.bitrateKbps,
    required this.filePath,
    required this.createdAtEpochMs,
    this.manualCategory,
    this.coverArtPath,
    this.audioHash,
    this.playbackStartSeconds = 0,
    this.playbackEndSeconds,
  });

  final String id;
  final String title;
  final String author;
  final String sourceUrl;
  final MediaSourceProvider sourceProvider;
  final int durationSeconds;
  final AudioOutputFormat audioFormat;
  final int bitrateKbps;
  final String filePath;
  final String? coverArtPath;
  final String? audioHash;
  final int playbackStartSeconds;
  final int? playbackEndSeconds;
  final MediaCategory? manualCategory;
  final int createdAtEpochMs;

  NewMediaItemRecord withoutCategory() => NewMediaItemRecord(
    id: id,
    title: title,
    author: author,
    sourceUrl: sourceUrl,
    sourceProvider: sourceProvider,
    durationSeconds: durationSeconds,
    audioFormat: audioFormat,
    bitrateKbps: bitrateKbps,
    filePath: filePath,
    coverArtPath: coverArtPath,
    audioHash: audioHash,
    playbackStartSeconds: playbackStartSeconds,
    playbackEndSeconds: playbackEndSeconds,
    createdAtEpochMs: createdAtEpochMs,
  );
}

final class MediaLibraryFilter {
  const MediaLibraryFilter({this.category, this.searchQuery});

  final MediaCategory? category;
  final String? searchQuery;
}
