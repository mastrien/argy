import 'dart:async';

import 'package:argy/domain/appearance/argy_accent_color.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/media/audio_output_format.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:argy/domain/media/media_playback_padding.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:argy/domain/media/playlist_summary.dart';
import 'package:argy/domain/playback/podcast_playback.dart';
import 'package:argy/domain/settings/app_settings.dart';
import 'package:argy/services/app_settings_port.dart';
import 'package:argy/services/media_library_port.dart';
import 'package:argy/services/playlist_library_port.dart';

MediaItem sampleMediaItem(
  String id, {
  String title = 'Faixa',
  String author = 'Autor',
  int durationSeconds = 200,
  MediaCategory category = MediaCategory.music,
  int playbackStartSeconds = 0,
  int? playbackEndSeconds,
}) => MediaItem(
  id: id,
  title: title,
  author: author,
  sourceUrl: 'https://example.com/$id',
  sourceProvider: MediaSourceProvider.youtube,
  durationSeconds: durationSeconds,
  category: category,
  isCategoryManual: false,
  audioFormat: AudioOutputFormat.mp3,
  bitrateKbps: 320,
  filePath: '/music/$id.mp3',
  playbackStartSeconds: playbackStartSeconds,
  playbackEndSeconds: playbackEndSeconds,
  lastPositionSeconds: 0,
  createdAtEpochMs: 1,
);

extension SampleMediaItemSource on MediaItem {
  MediaItem copyWithSourceUrl(String sourceUrl) =>
      _copyMediaItem(this, sourceUrl: sourceUrl);
}

MediaItem _copyMediaItem(
  MediaItem old, {
  String? title,
  String? author,
  String? sourceUrl,
  MediaCategory? category,
  bool? isCategoryManual,
  String? audioHash,
  String? filePath,
  int? playbackStartSeconds,
  int? playbackEndSeconds,
  bool clearPlaybackEnd = false,
  int? lastPositionSeconds,
}) => MediaItem(
  id: old.id,
  title: title ?? old.title,
  author: author ?? old.author,
  sourceUrl: sourceUrl ?? old.sourceUrl,
  sourceProvider: old.sourceProvider,
  durationSeconds: old.durationSeconds,
  category: category ?? old.category,
  isCategoryManual: isCategoryManual ?? old.isCategoryManual,
  audioFormat: old.audioFormat,
  bitrateKbps: old.bitrateKbps,
  filePath: filePath ?? old.filePath,
  coverArtPath: old.coverArtPath,
  audioHash: audioHash ?? old.audioHash,
  playbackStartSeconds: playbackStartSeconds ?? old.playbackStartSeconds,
  playbackEndSeconds: clearPlaybackEnd
      ? null
      : (playbackEndSeconds ?? old.playbackEndSeconds),
  lastPositionSeconds: lastPositionSeconds ?? old.lastPositionSeconds,
  createdAtEpochMs: old.createdAtEpochMs,
);

class InMemoryMediaLibrary implements MediaLibraryPort, PlaylistLibraryPort {
  InMemoryMediaLibrary([Iterable<MediaItem> items = const []])
    : items = [...items];

  final List<MediaItem> items;
  final List<PlaylistSummary> playlists = [];
  final Map<String, List<String>> tracksByPlaylist = {};
  bool failsOnWrite = false;
  bool failsOnInsert = false;
  Completer<void>? bulkAddGate;
  final Map<String, Completer<void>> trackListGates = {};

  @override
  Future<MediaItem> insertMediaItem(NewMediaItemRecord record) async {
    if (failsOnInsert) throw const ArgyPersistenceError('banco indisponível');
    final item = MediaItem(
      id: record.id,
      title: record.title,
      author: record.author,
      sourceUrl: record.sourceUrl,
      sourceProvider: record.sourceProvider,
      durationSeconds: record.durationSeconds,
      category:
          record.manualCategory ??
          classifyMediaCategoryByDuration(record.durationSeconds),
      isCategoryManual: record.manualCategory != null,
      audioFormat: record.audioFormat,
      bitrateKbps: record.bitrateKbps,
      filePath: record.filePath,
      coverArtPath: record.coverArtPath,
      audioHash: record.audioHash,
      playbackStartSeconds: record.playbackStartSeconds,
      playbackEndSeconds: record.playbackEndSeconds,
      lastPositionSeconds: 0,
      createdAtEpochMs: record.createdAtEpochMs,
    );
    items.add(item);
    return item;
  }

  @override
  Future<MediaItem?> findByAudioHash(String audioHash) async {
    final matches = [
      for (final item in items)
        if (item.audioHash == audioHash && item.hasLocalAudio) item,
    ];
    if (matches.isEmpty) return null;
    matches.sort((a, b) {
      final byCreated = a.createdAtEpochMs.compareTo(b.createdAtEpochMs);
      return byCreated != 0 ? byCreated : a.id.compareTo(b.id);
    });
    return matches.first;
  }

  @override
  Future<bool> fillEmptyEntry(String mediaId, NewMediaItemRecord record) async {
    final index = items.indexWhere((item) => item.id == mediaId);
    if (index < 0 || items[index].hasLocalAudio) return false;
    items[index] = _copyMediaItem(
      items[index],
      filePath: record.filePath,
      audioHash: record.audioHash,
      category: record.manualCategory,
      isCategoryManual: record.manualCategory == null ? null : true,
    );
    return true;
  }

  @override
  Future<void> emptyEntry(String mediaId) async {
    final index = items.indexWhere((item) => item.id == mediaId);
    if (index >= 0) {
      items[index] = _copyMediaItem(items[index], filePath: '');
    }
  }

  @override
  Future<MediaItem> updateAudioHash(String mediaId, String audioHash) async {
    _throwIfFailing();
    final index = items.indexWhere((item) => item.id == mediaId);
    if (index < 0) throw const ArgyNotFoundError('Áudio inexistente.');
    return items[index] = _copyMediaItem(items[index], audioHash: audioHash);
  }

  @override
  Future<List<MediaItem>> listMediaItems(MediaLibraryFilter filter) async {
    final query = filter.searchQuery?.trim().toLowerCase() ?? '';
    return [
      for (final item in items)
        if ((filter.category == null || item.category == filter.category) &&
            (query.isEmpty ||
                item.title.toLowerCase().contains(query) ||
                item.author.toLowerCase().contains(query)))
          item,
    ];
  }

  @override
  Future<MediaItem> updateMediaCategory(
    String mediaId,
    MediaCategory category,
  ) async {
    _throwIfFailing();
    final index = items.indexWhere((item) => item.id == mediaId);
    return items[index] = _copyMediaItem(
      items[index],
      category: category,
      isCategoryManual: true,
    );
  }

  @override
  Future<MediaItem> updateMediaMetadata(
    String mediaId, {
    required String title,
    required String author,
    MediaPlaybackPadding? playbackPadding,
  }) async {
    _throwIfFailing();
    final index = items.indexWhere((item) => item.id == mediaId);
    if (index < 0) throw const ArgyNotFoundError('Áudio inexistente.');
    final old = items[index];
    final validPadding = playbackPadding == null
        ? null
        : validateMediaPlaybackPadding(
            startSeconds: playbackPadding.startSeconds,
            endSeconds: playbackPadding.endSeconds,
            durationSeconds: old.durationSeconds,
          );
    return items[index] = _copyMediaItem(
      old,
      title: title,
      author: author,
      playbackStartSeconds: validPadding?.startSeconds,
      playbackEndSeconds: validPadding?.endSeconds,
      clearPlaybackEnd: validPadding != null && validPadding.endSeconds == null,
    );
  }

  final List<(String, int)> savedPositions = [];
  Completer<void>? saveGate;

  /// Cada gravação consome o próximo portão (em ordem de chamada), para os
  /// testes liberarem as gravações fora de ordem.
  final List<Completer<void>> saveGateQueue = [];

  @override
  Future<MediaItem> updatePlaybackPosition(
    String mediaId,
    int positionSeconds,
  ) async {
    _throwIfFailing();
    final queuedGate = saveGateQueue.isEmpty ? null : saveGateQueue.removeAt(0);
    await queuedGate?.future;
    await saveGate?.future;
    final index = items.indexWhere((item) => item.id == mediaId);
    if (index < 0) throw const ArgyNotFoundError('Áudio inexistente.');
    final old = items[index];
    final clamped = clampPlaybackPositionSeconds(
      positionSeconds,
      old.durationSeconds,
    );
    savedPositions.add((mediaId, clamped));
    return items[index] = _copyMediaItem(old, lastPositionSeconds: clamped);
  }

  @override
  Future<void> deleteMediaItem(String mediaId) async {
    _throwIfFailing();
    items.removeWhere((item) => item.id == mediaId);
    for (final ids in tracksByPlaylist.values) {
      ids.remove(mediaId);
    }
  }

  @override
  Future<PlaylistSummary> createPlaylist(
    String playlistId,
    String name,
    int createdAtEpochMs,
  ) async {
    _throwIfFailing();
    final created = PlaylistSummary(
      id: playlistId,
      name: name.trim(),
      trackCount: 0,
      createdAtEpochMs: createdAtEpochMs,
    );
    playlists.insert(0, created);
    tracksByPlaylist[playlistId] = [];
    return created;
  }

  @override
  Future<List<PlaylistSummary>> listPlaylists() async => [
    for (final playlist in playlists)
      PlaylistSummary(
        id: playlist.id,
        name: playlist.name,
        trackCount: tracksByPlaylist[playlist.id]!.length,
        createdAtEpochMs: playlist.createdAtEpochMs,
        previewCovers: [
          for (final id in tracksByPlaylist[playlist.id]!.take(4))
            for (final item in items.where((candidate) => candidate.id == id))
              PlaylistCoverTile(
                category: item.category,
                coverArtPath: item.coverArtPath,
              ),
        ],
      ),
  ];

  @override
  Future<void> deletePlaylist(String playlistId) async {
    playlists.removeWhere((playlist) => playlist.id == playlistId);
    tracksByPlaylist.remove(playlistId);
  }

  @override
  Future<void> addTrackToPlaylist(String playlistId, String mediaId) =>
      addTracksToPlaylist(playlistId, [mediaId]);

  @override
  Future<void> addTracksToPlaylist(
    String playlistId,
    List<String> mediaIds,
  ) async {
    await bulkAddGate?.future;
    _throwIfFailing();
    final ids = tracksByPlaylist[playlistId];
    if (ids == null) throw const ArgyNotFoundError('Playlist inexistente.');
    for (final mediaId in mediaIds) {
      if (!ids.contains(mediaId)) ids.add(mediaId);
    }
  }

  @override
  Future<void> removeTrackFromPlaylist(
    String playlistId,
    String mediaId,
  ) async => tracksByPlaylist[playlistId]?.remove(mediaId);

  @override
  Future<void> replaceTrackInPlaylists(
    String removedMediaId,
    String keptMediaId,
  ) async {
    _throwIfFailing();
    if (removedMediaId == keptMediaId) return;
    for (final ids in tracksByPlaylist.values) {
      final removedIndex = ids.indexOf(removedMediaId);
      if (removedIndex < 0) continue;
      if (ids.contains(keptMediaId)) {
        ids.removeAt(removedIndex);
      } else {
        ids[removedIndex] = keptMediaId;
      }
    }
  }

  @override
  Future<List<MediaItem>> listPlaylistTracks(String playlistId) async {
    await trackListGates[playlistId]?.future;
    return [
      for (final id in tracksByPlaylist[playlistId] ?? <String>[])
        items.firstWhere((item) => item.id == id),
    ];
  }

  void _throwIfFailing() {
    if (failsOnWrite) throw const ArgyPersistenceError('banco indisponível');
  }
}

class InMemoryAppSettings implements AppSettingsPort {
  AppSettings stored = const AppSettings.initial();
  bool failsOnSave = false;

  @override
  Future<AppSettings> loadAppSettings() async => stored;

  @override
  Future<AppSettings> saveAppSettings(AppSettings settings) async {
    if (failsOnSave) throw const ArgyPersistenceError('disco cheio');
    return stored = validateAppSettings(
      settings,
    ).copyWith(accentColor: stored.accentColor);
  }

  @override
  Future<void> saveAccentColor(ArgyAccentColor accentColor) async {
    stored = stored.copyWith(accentColor: accentColor);
  }
}
