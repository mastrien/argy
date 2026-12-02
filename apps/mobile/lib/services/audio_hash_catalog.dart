import 'dart:developer';

import '../domain/media/audio_output_format.dart';
import '../domain/media/media_item.dart';
import 'download_cancel_token.dart';
import 'media_library_port.dart';
import 'media_tools_port.dart';

typedef AudioFileSizeLookup = Future<int?> Function(String path);

class AudioHashCatalog {
  const AudioHashCatalog({
    required this._library,
    required this._tools,
    required this._fileSizeBytes,
  });

  final MediaLibraryPort _library;
  final MediaToolsPort _tools;
  final AudioFileSizeLookup _fileSizeBytes;

  Future<String> hashFile(
    String audioPath, {
    DownloadCancelToken? cancelToken,
  }) => _tools.computeAudioStreamHash(audioPath, cancelToken: cancelToken);

  /// Procura primeiro pelo índice de hash; se não achar, calcula o hash das
  /// faixas antigas ainda sem `audioHash` que tenham mesmo formato e duração.
  Future<MediaItem?> findExistingDuplicate(
    String audioHash, {
    required AudioOutputFormat format,
    required int durationSeconds,
    DownloadCancelToken? cancelToken,
  }) async {
    final indexed = await _library.findByAudioHash(audioHash);
    if (indexed != null) return indexed;
    return _backfillMatchingCandidate(
      audioHash,
      format: format,
      durationSeconds: durationSeconds,
      cancelToken: cancelToken,
    );
  }

  Future<MediaItem?> _backfillMatchingCandidate(
    String audioHash, {
    required AudioOutputFormat format,
    required int durationSeconds,
    DownloadCancelToken? cancelToken,
  }) async {
    final existing = await _library.listMediaItems(const MediaLibraryFilter());
    for (final item in existing) {
      if (cancelToken?.isCancelled ?? false) {
        throw DownloadCancelled(cancelToken!.reason);
      }
      if (!_isCandidate(item, format, durationSeconds)) continue;
      final size = await _fileSizeBytes(item.filePath);
      if (size == null || size == 0) continue;
      final computed = await _tryComputeAndSaveHash(item, cancelToken);
      if (computed == audioHash) return computedItem(item, audioHash);
    }
    return null;
  }

  bool _isCandidate(
    MediaItem item,
    AudioOutputFormat format,
    int durationSeconds,
  ) {
    if (item.audioHash != null || item.audioFormat != format) return false;
    if (durationSeconds == 0 || item.durationSeconds == 0) return true;
    return (item.durationSeconds - durationSeconds).abs() <= 2;
  }

  Future<String?> _tryComputeAndSaveHash(
    MediaItem item,
    DownloadCancelToken? cancelToken,
  ) async {
    try {
      final hash = await _tools.computeAudioStreamHash(
        item.filePath,
        cancelToken: cancelToken,
      );
      await _library.updateAudioHash(item.id, hash);
      return hash;
    } on DownloadCancelled {
      rethrow;
    } on Object catch (error) {
      if (cancelToken?.isCancelled ?? false) {
        throw DownloadCancelled(cancelToken!.reason);
      }
      log(
        'Não foi possível calcular hash legado de ${item.id}: $error',
        name: 'argy.dedup',
      );
      return null;
    }
  }

  MediaItem computedItem(MediaItem item, String audioHash) => MediaItem(
    id: item.id,
    title: item.title,
    author: item.author,
    sourceUrl: item.sourceUrl,
    sourceProvider: item.sourceProvider,
    durationSeconds: item.durationSeconds,
    category: item.category,
    isCategoryManual: item.isCategoryManual,
    audioFormat: item.audioFormat,
    bitrateKbps: item.bitrateKbps,
    filePath: item.filePath,
    coverArtPath: item.coverArtPath,
    audioHash: audioHash,
    lastPositionSeconds: item.lastPositionSeconds,
    createdAtEpochMs: item.createdAtEpochMs,
  );
}
