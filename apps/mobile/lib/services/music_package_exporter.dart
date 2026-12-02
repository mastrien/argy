import '../domain/argy_error.dart';
import '../domain/media/media_item.dart';
import '../domain/package/music_package_manifest.dart';
import 'audio_file_store_port.dart';
import 'download_cancel_token.dart';
import 'music_package_ports.dart';

final class PackageSkippedTrack {
  const PackageSkippedTrack({required this.title, required this.reason});

  final String title;
  final String reason;
}

final class PackageExportResult {
  const PackageExportResult({
    required this.path,
    required this.exportedCount,
    required this.skipped,
  });

  final String path;
  final int exportedCount;
  final List<PackageSkippedTrack> skipped;
}

typedef PackageClock = DateTime Function();

class MusicPackageExporter {
  MusicPackageExporter({
    required this._writer,
    required this._files,
    required this._appVersion,
    this._clock = DateTime.now,
  });

  final MusicPackageWriterPort _writer;
  final AudioFileStorePort _files;
  final String _appVersion;
  final PackageClock _clock;

  /// Grava o pacote em `directory`. Faixas sem arquivo de áudio são puladas e
  /// listadas no resultado; a capa é opcional.
  Future<PackageExportResult> export(
    List<MediaItem> items, {
    required String directory,
    required DownloadCancelToken cancelToken,
    PackageProgress? onProgress,
  }) async {
    if (items.isEmpty) {
      throw const ArgyInvalidInputError('Escolha ao menos uma faixa.');
    }
    final skipped = <PackageSkippedTrack>[];
    final tracks = <PackageTrack>[];
    final files = <PackageSourceFile>[];
    final seenIds = <String>{};
    for (final item in items) {
      if (!seenIds.add(item.id)) continue;
      final prepared = await _prepare(item, tracks.length + 1);
      if (prepared == null) {
        skipped.add(
          PackageSkippedTrack(
            title: item.title,
            reason: 'O arquivo de áudio não foi encontrado.',
          ),
        );
        continue;
      }
      tracks.add(prepared.track);
      files.addAll(prepared.files);
    }
    if (tracks.isEmpty) {
      throw const ArgyNotFoundError(
        'Nenhum dos arquivos de áudio escolhidos foi encontrado.',
      );
    }
    final target = await _freeTargetPath(directory);
    await _writeAtomically(target, tracks, files, cancelToken, onProgress);
    return PackageExportResult(
      path: target,
      exportedCount: tracks.length,
      skipped: skipped,
    );
  }

  Future<({PackageTrack track, List<PackageSourceFile> files})?> _prepare(
    MediaItem item,
    int number,
  ) async {
    if ((await _files.sizeBytes(item.filePath) ?? 0) == 0) return null;
    final audioEntry = 'audio/$number.${item.audioFormat.name}';
    final cover = await _coverOf(item, number);
    final track = PackageTrack(
      id: item.id,
      title: item.title,
      author: item.author,
      category: item.category,
      isCategoryManual: item.isCategoryManual,
      sourceProvider: item.sourceProvider,
      sourceUrl: item.sourceUrl,
      durationSeconds: item.durationSeconds,
      audioFormat: item.audioFormat,
      bitrateKbps: item.bitrateKbps,
      audioEntry: audioEntry,
      coverEntry: cover?.entry,
      audioHash: item.audioHash,
      createdAtEpochMs: item.createdAtEpochMs,
    );
    return (
      track: track,
      files: [
        PackageSourceFile(entry: audioEntry, localPath: item.filePath),
        ?cover,
      ],
    );
  }

  Future<PackageSourceFile?> _coverOf(MediaItem item, int number) async {
    final path = item.coverArtPath;
    if (path == null || path.startsWith('http')) return null;
    if ((await _files.sizeBytes(path) ?? 0) == 0) return null;
    final dot = path.lastIndexOf('.');
    final extension = dot < 0 ? '' : path.substring(dot + 1).toLowerCase();
    if (!const {'jpg', 'jpeg', 'png', 'webp'}.contains(extension)) return null;
    return PackageSourceFile(
      entry: 'covers/$number.$extension',
      localPath: path,
    );
  }

  Future<void> _writeAtomically(
    String target,
    List<PackageTrack> tracks,
    List<PackageSourceFile> files,
    DownloadCancelToken cancelToken,
    PackageProgress? onProgress,
  ) async {
    final partial = '$target.part';
    final manifest = MusicPackageManifest(
      createdAtEpochMs: _clock().millisecondsSinceEpoch,
      appVersion: _appVersion,
      tracks: tracks,
    );
    try {
      await _writer.write(
        partial,
        manifest,
        files,
        cancelToken: cancelToken,
        onProgress: onProgress,
      );
      await _files.replace(partial, target);
    } on Object {
      await _files.deleteIfExists(partial);
      rethrow;
    }
  }

  Future<String> _freeTargetPath(String directory) async {
    final now = _clock();
    String two(int value) => value.toString().padLeft(2, '0');
    final stamp =
        '${now.year}${two(now.month)}${two(now.day)}-'
        '${two(now.hour)}${two(now.minute)}${two(now.second)}';
    final base = directory.endsWith('/')
        ? directory.substring(0, directory.length - 1)
        : directory;
    var candidate = '$base/argy-pacote-$stamp.zip';
    for (
      var attempt = 2;
      await _files.sizeBytes(candidate) != null;
      attempt++
    ) {
      candidate = '$base/argy-pacote-$stamp-$attempt.zip';
    }
    return candidate;
  }
}
