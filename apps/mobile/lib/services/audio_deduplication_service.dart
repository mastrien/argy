import '../domain/argy_error.dart';
import '../domain/downloads/download_source_detection.dart';
import '../domain/media/audio_duplicate_group.dart';
import '../domain/media/media_item.dart';
import 'audio_file_store_port.dart';
import 'download_cancel_token.dart';
import 'download_workspace_port.dart';
import 'media_library_port.dart';
import 'playlist_library_port.dart';

typedef DeduplicationProgress = void Function(int done, int total);

class AudioDeduplicationService {
  const AudioDeduplicationService({
    required this._library,
    required this._playlists,
    required this._files,
    required this._workspace,
  });

  final MediaLibraryPort _library;
  final PlaylistLibraryPort _playlists;
  final AudioFileStorePort _files;
  final DownloadWorkspacePort _workspace;

  Future<AudioDeduplicationScanResult> scan({
    required DownloadCancelToken cancelToken,
    DeduplicationProgress? onProgress,
  }) async {
    // Uma entrada sem áudio não é um arquivo ilegível: não há o que comparar.
    final items = [
      for (final item in await _library.listMediaItems(
        const MediaLibraryFilter(),
      ))
        if (item.hasLocalAudio) item,
    ];
    final bySourceKey = <String, List<MediaItem>>{};
    final sizeById = <String, int>{};
    var unreadableCount = 0;

    for (var i = 0; i < items.length; i++) {
      _throwIfCancelled(cancelToken);
      onProgress?.call(i, items.length);
      final item = items[i];
      final bytes = await _files.sizeBytes(item.filePath);
      _throwIfCancelled(cancelToken);
      final sourceKey = canonicalMediaSourceKey(
        item.sourceProvider,
        item.sourceUrl,
      );
      if (bytes == null || bytes == 0 || sourceKey == null) {
        unreadableCount++;
        continue;
      }
      sizeById[item.id] = bytes;
      bySourceKey.putIfAbsent(sourceKey, () => []).add(item);
    }

    _throwIfCancelled(cancelToken);
    onProgress?.call(items.length, items.length);

    final groups = <AudioDuplicateGroup>[];
    for (final entry in bySourceKey.entries) {
      if (entry.value.length < 2) continue;
      final kept = selectCanonicalMediaItem(entry.value);
      final ordered = [
        kept,
        for (final item in entry.value)
          if (item.id != kept.id) item,
      ];
      final reclaimable = ordered
          .skip(1)
          .fold<int>(0, (sum, item) => sum + (sizeById[item.id] ?? 0));
      groups.add(
        AudioDuplicateGroup(
          sourceKey: entry.key,
          items: ordered,
          kept: kept,
          reclaimableBytes: reclaimable,
        ),
      );
    }

    return AudioDeduplicationScanResult(
      totalItems: items.length,
      unreadableCount: unreadableCount,
      groups: groups,
    );
  }

  Future<AudioDeduplicationCleanupResult> removeDuplicates(
    List<AudioDuplicateGroup> groups, {
    required DownloadCancelToken cancelToken,
    Map<String, String> keptIdBySourceKey = const {},
    DeduplicationProgress? onProgress,
  }) async {
    final pairs = _collectRemovals(groups, keptIdBySourceKey);
    var removedCount = 0;
    var freedBytes = 0;
    final failedTitles = <String>[];

    for (var i = 0; i < pairs.length; i++) {
      _throwIfCancelled(cancelToken);
      onProgress?.call(i, pairs.length);
      final (kept, duplicate) = pairs[i];
      try {
        freedBytes += await _removeOne(kept: kept, duplicate: duplicate);
        removedCount++;
      } on DownloadCancelled {
        rethrow;
      } on Object {
        if (cancelToken.isCancelled) {
          throw DownloadCancelled(cancelToken.reason);
        }
        failedTitles.add(duplicate.title);
      }
    }

    _throwIfCancelled(cancelToken);
    onProgress?.call(pairs.length, pairs.length);
    return AudioDeduplicationCleanupResult(
      removedCount: removedCount,
      freedBytes: freedBytes,
      failedTitles: failedTitles,
    );
  }

  List<(MediaItem, MediaItem)> _collectRemovals(
    List<AudioDuplicateGroup> groups,
    Map<String, String> keptIdBySourceKey,
  ) {
    final pairs = <(MediaItem, MediaItem)>[];
    for (final group in groups) {
      final chosenId = keptIdBySourceKey[group.sourceKey];
      final kept = group.items.firstWhere(
        (item) => item.id == chosenId,
        orElse: () => group.kept,
      );
      for (final item in group.items) {
        if (item.id != kept.id) pairs.add((kept, item));
      }
    }
    return pairs;
  }

  Future<int> _removeOne({
    required MediaItem kept,
    required MediaItem duplicate,
  }) async {
    final keptBytes = await _files.sizeBytes(kept.filePath);
    if (keptBytes == null || keptBytes == 0) {
      throw ArgyNotFoundError(
        'Não foi possível ler o arquivo de "${kept.title}", que seria mantido.',
      );
    }
    final keptKey = canonicalMediaSourceKey(
      kept.sourceProvider,
      kept.sourceUrl,
    );
    final duplicateKey = canonicalMediaSourceKey(
      duplicate.sourceProvider,
      duplicate.sourceUrl,
    );
    if (keptKey == null || keptKey != duplicateKey) {
      throw const ArgyInvalidInputError(
        'As faixas não vêm do mesmo link de origem.',
      );
    }
    await _playlists.replaceTrackInPlaylists(duplicate.id, kept.id);
    await _library.deleteMediaItem(duplicate.id);
    var freed = 0;
    if (duplicate.filePath != kept.filePath) {
      freed = await _files.sizeBytes(duplicate.filePath) ?? 0;
      await _files.deleteIfExists(duplicate.filePath);
    }
    final cover = duplicate.coverArtPath;
    if (cover != null &&
        cover != kept.coverArtPath &&
        !cover.startsWith('http')) {
      await _workspace.deleteFile(cover);
    }
    return freed;
  }

  void _throwIfCancelled(DownloadCancelToken token) {
    if (token.isCancelled) throw DownloadCancelled(token.reason);
  }
}
