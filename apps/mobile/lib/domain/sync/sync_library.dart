import '../media/audio_output_format.dart';
import '../media/media_category.dart';
import '../media/media_source_provider.dart';

/// Uma faixa como a sincronização a enxerga, igual nos dois aparelhos.
final class SyncTrack {
  const SyncTrack({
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
    required this.createdAtEpochMs,
    required this.hasAudio,
    this.hasCover = false,
    this.audioHash,
    this.playbackStartSeconds = 0,
    this.playbackEndSeconds,
    this.lastPositionSeconds = 0,
    this.lastPlayedAtEpochMs,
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
  final int createdAtEpochMs;

  /// Este lado tem o arquivo; sem ele a faixa é uma entrada sem áudio.
  final bool hasAudio;
  final bool hasCover;
  final String? audioHash;
  final int playbackStartSeconds;
  final int? playbackEndSeconds;
  final int lastPositionSeconds;
  final int? lastPlayedAtEpochMs;

  SyncTrack copyWith({
    String? id,
    String? title,
    String? author,
    MediaCategory? category,
    bool? isCategoryManual,
    ({int start, int? end})? padding,
    int? lastPositionSeconds,
    int? lastPlayedAtEpochMs,
    bool? hasAudio,
    bool? hasCover,
  }) => SyncTrack(
    id: id ?? this.id,
    title: title ?? this.title,
    author: author ?? this.author,
    sourceUrl: sourceUrl,
    sourceProvider: sourceProvider,
    durationSeconds: durationSeconds,
    category: category ?? this.category,
    isCategoryManual: isCategoryManual ?? this.isCategoryManual,
    audioFormat: audioFormat,
    bitrateKbps: bitrateKbps,
    createdAtEpochMs: createdAtEpochMs,
    hasAudio: hasAudio ?? this.hasAudio,
    hasCover: hasCover ?? this.hasCover,
    audioHash: audioHash,
    playbackStartSeconds: padding == null
        ? playbackStartSeconds
        : padding.start,
    playbackEndSeconds: padding == null ? playbackEndSeconds : padding.end,
    lastPositionSeconds: lastPositionSeconds ?? this.lastPositionSeconds,
    lastPlayedAtEpochMs: lastPlayedAtEpochMs ?? this.lastPlayedAtEpochMs,
  );

  /// Os campos que a sincronização altera numa faixa existente.
  (String, String, MediaCategory, bool, int, int?, int) get editable => (
    title,
    author,
    category,
    isCategoryManual,
    playbackStartSeconds,
    playbackEndSeconds,
    lastPositionSeconds,
  );
}

final class SyncPlaylist {
  const SyncPlaylist({
    required this.id,
    required this.name,
    required this.createdAtEpochMs,
    required this.trackIds,
  });

  final String id;
  final String name;
  final int createdAtEpochMs;
  final List<String> trackIds;
}

final class SyncLibrary {
  const SyncLibrary({this.tracks = const [], this.playlists = const []});

  final List<SyncTrack> tracks;
  final List<SyncPlaylist> playlists;
}
