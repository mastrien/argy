import 'dart:async';
import 'dart:developer';

import '../domain/argy_error.dart';
import '../domain/downloads/audio_output_path.dart';
import '../domain/media/empty_entry.dart';
import '../domain/media/media_item.dart';
import '../domain/package/music_package_manifest.dart';
import '../domain/package/package_track_match.dart';
import 'app_settings_port.dart';
import 'audio_file_store_port.dart';
import 'audio_hash_catalog.dart';
import 'download_cancel_token.dart';
import 'download_workspace_port.dart';
import 'media_library_port.dart';
import 'music_package_ports.dart';
import 'package_cover_extractor.dart';

typedef PackageIdFactory = String Function(String prefix);

final class PackageTrackPreview {
  const PackageTrackPreview({
    required this.track,
    required this.audioBytes,
    required this.alreadyInLibrary,
  });

  final PackageTrack track;
  final int audioBytes;

  /// Já existe uma faixa igual na biblioteca (mesma origem, ou mesmo título,
  /// autor e duração). Não impede a importação.
  final bool alreadyInLibrary;
}

final class PackagePreview {
  const PackagePreview._(this._contents, this.tracks);

  final MusicPackageContents _contents;
  final List<PackageTrackPreview> tracks;

  Future<void> close() => _contents.close();
}

final class PackageImportFailure {
  const PackageImportFailure({required this.title, required this.reason});

  final String title;
  final String reason;
}

final class PackageDuplicateTrack {
  const PackageDuplicateTrack({
    required this.title,
    required this.existingTitle,
  });

  final String title;
  final String existingTitle;
}

final class PackageImportResult {
  const PackageImportResult({
    required this.importedCount,
    required this.failures,
    required this.wasCancelled,
    this.skippedDuplicates = const [],
  });

  final int importedCount;
  final List<PackageImportFailure> failures;
  final List<PackageDuplicateTrack> skippedDuplicates;

  /// Cancelado: nada do que foi importado nesta operação ficou.
  final bool wasCancelled;
}

class MusicPackageImporter {
  MusicPackageImporter({
    required this._reader,
    required this._library,
    required this._settings,
    required this._files,
    required this._workspace,
    required this._newId,
    this._hashes,
  });

  final MusicPackageReaderPort _reader;
  final MediaLibraryPort _library;
  final AppSettingsPort _settings;
  final AudioFileStorePort _files;
  final DownloadWorkspacePort _workspace;
  final PackageIdFactory _newId;
  final AudioHashCatalog? _hashes;

  /// Abre e valida o pacote, sem gravar nada na biblioteca. Quem chama fecha
  /// o resultado com [PackagePreview.close].
  Future<PackagePreview> inspect(String zipPath) async {
    final contents = await _reader.open(zipPath);
    try {
      final existing = await _library.listMediaItems(
        const MediaLibraryFilter(),
      );
      return PackagePreview._(contents, [
        for (final track in contents.manifest.tracks)
          PackageTrackPreview(
            track: track,
            audioBytes: contents.sizeOf(track.audioEntry),
            alreadyInLibrary: existing.any(
              (item) => isAlreadyInLibrary(item, track),
            ),
          ),
      ]);
    } on Object {
      await contents.close();
      rethrow;
    }
  }

  /// Importa as faixas escolhidas, na ordem do pacote. Uma falha em uma faixa
  /// não impede as outras; cancelar desfaz tudo o que esta operação criou.
  Future<PackageImportResult> import(
    PackagePreview preview,
    Set<String> selectedTrackIds, {
    required DownloadCancelToken cancelToken,
    PackageProgress? onProgress,
  }) async {
    final chosen = [
      for (final entry in preview.tracks)
        if (selectedTrackIds.contains(entry.track.id)) entry.track,
    ];
    if (chosen.isEmpty) {
      throw const ArgyInvalidInputError('Escolha ao menos uma faixa.');
    }
    final directory = (await _settings.loadAppSettings()).outputDirectory;
    await _workspace.ensureDirectory(directory);
    final created = <_Imported>[];
    final failures = <PackageImportFailure>[];
    final skippedDuplicates = <PackageDuplicateTrack>[];
    final importedByHash = <String, String>{};
    try {
      for (var i = 0; i < chosen.length; i++) {
        _throwIfCancelled(cancelToken);
        onProgress?.call(i, chosen.length);
        final track = chosen[i];
        try {
          final outcome = await _importOne(
            preview._contents,
            track,
            directory,
            cancelToken,
            importedByHash,
          );
          if (outcome.duplicate case final duplicate?) {
            skippedDuplicates.add(duplicate);
          } else if (outcome.imported case final imported?) {
            created.add(imported);
            if (outcome.audioHash case final hash?) {
              importedByHash[hash] = track.title;
            }
          }
        } on DownloadCancelled {
          rethrow;
        } on Object catch (error) {
          failures.add(
            PackageImportFailure(title: track.title, reason: _reasonOf(error)),
          );
        }
      }
      _throwIfCancelled(cancelToken);
      onProgress?.call(chosen.length, chosen.length);
      return PackageImportResult(
        importedCount: created.length,
        failures: failures,
        skippedDuplicates: skippedDuplicates,
        wasCancelled: false,
      );
    } on DownloadCancelled {
      await _rollBack(created);
      return const PackageImportResult(
        importedCount: 0,
        failures: [],
        wasCancelled: true,
      );
    }
  }

  Future<_ImportTrackOutcome> _importOne(
    MusicPackageContents contents,
    PackageTrack track,
    String directory,
    DownloadCancelToken cancelToken,
    Map<String, String> importedByHash,
  ) async {
    final mediaId = _newId('media');
    final audioPath = buildAudioOutputPath(
      outputDirectory: directory,
      title: track.title,
      mediaId: mediaId,
      format: track.audioFormat,
    );
    final temporary = importTempPathFor(audioPath);
    final imported = _Imported(mediaId, audioPath);
    try {
      await _extractToTemp(contents, track, temporary, cancelToken);
      final audioHash = await _hashTemporaryAudio(temporary, cancelToken);
      if (audioHash != null) {
        final existingTitle = await _findDuplicateTitle(
          audioHash,
          track,
          importedByHash,
          cancelToken,
        );
        if (existingTitle != null) {
          await _files.deleteIfExists(temporary);
          return (
            imported: null,
            duplicate: PackageDuplicateTrack(
              title: track.title,
              existingTitle: existingTitle,
            ),
            audioHash: null,
          );
        }
      }
      await _promoteTempAudio(temporary, audioPath);
      imported.coverPath = await extractPackageCover(
        _workspace,
        contents,
        track,
        mediaId,
        cancelToken,
      );
      await _store(
        imported,
        NewMediaItemRecord(
          id: mediaId,
          title: track.title,
          author: track.author,
          sourceUrl: track.sourceUrl,
          sourceProvider: track.sourceProvider,
          durationSeconds: track.durationSeconds,
          audioFormat: track.audioFormat,
          bitrateKbps: track.bitrateKbps,
          filePath: audioPath,
          coverArtPath: imported.coverPath,
          audioHash: audioHash,
          manualCategory: track.isCategoryManual ? track.category : null,
          createdAtEpochMs: track.createdAtEpochMs,
        ),
      );
      return (imported: imported, duplicate: null, audioHash: audioHash);
    } on Object {
      await _files.deleteIfExists(temporary);
      await _discard(imported);
      rethrow;
    }
  }

  // Escreve num arquivo escondido e só então dá o nome final: um app que morre
  // no meio não deixa um áudio pela metade na pasta de músicas.
  Future<void> _extractToTemp(
    MusicPackageContents contents,
    PackageTrack track,
    String temporary,
    DownloadCancelToken cancelToken,
  ) async {
    try {
      await contents.extractTo(
        track.audioEntry,
        temporary,
        cancelToken: cancelToken,
      );
    } on Object {
      await _files.deleteIfExists(temporary);
      rethrow;
    }
  }

  Future<String?> _hashTemporaryAudio(
    String temporary,
    DownloadCancelToken cancelToken,
  ) async {
    final hashes = _hashes;
    if (hashes == null) return null;
    return hashes.hashFile(temporary, cancelToken: cancelToken);
  }

  Future<String?> _findDuplicateTitle(
    String audioHash,
    PackageTrack track,
    Map<String, String> importedByHash,
    DownloadCancelToken cancelToken,
  ) async {
    final inBatch = importedByHash[audioHash];
    if (inBatch != null) return inBatch;
    final hashes = _hashes;
    if (hashes == null) return null;
    final existing = await hashes.findExistingDuplicate(
      audioHash,
      format: track.audioFormat,
      durationSeconds: track.durationSeconds,
      cancelToken: cancelToken,
    );
    return existing?.title;
  }

  Future<void> _promoteTempAudio(String temporary, String audioPath) async {
    try {
      await _files.replace(temporary, audioPath);
    } on Object {
      await _files.deleteIfExists(temporary);
      rethrow;
    }
  }

  /// Preenche a entrada que esperava este áudio ou cria a faixa.
  Future<void> _store(_Imported imported, NewMediaItemRecord record) async {
    final entry = findEmptyEntry(
      await _library.listMediaItems(const MediaLibraryFilter()),
      sourceProvider: record.sourceProvider,
      sourceUrl: record.sourceUrl,
      durationSeconds: record.durationSeconds,
      audioHash: record.audioHash,
    );
    // A categoria da entrada é do usuário; o pacote não a troca.
    if (entry != null &&
        await _library.fillEmptyEntry(entry.id, record.withoutCategory())) {
      imported.filledEntryId = entry.id;
      return;
    }
    await _library.insertMediaItem(record);
    imported.isInLibrary = true;
  }

  Future<void> _rollBack(List<_Imported> created) async {
    for (final imported in created.reversed) {
      await _discard(imported);
    }
  }

  Future<void> _discard(_Imported imported) async {
    try {
      if (imported.filledEntryId case final id?) {
        await _library.emptyEntry(id);
      }
      if (imported.isInLibrary) await _library.deleteMediaItem(imported.id);
    } on Object catch (error) {
      log('Faixa não removida ao desfazer: $error', name: 'argy.package');
    }
    try {
      await _files.deleteIfExists(imported.audioPath);
      final cover = imported.coverPath;
      if (cover != null) await _workspace.deleteFile(cover);
    } on Object catch (error) {
      log('Arquivo não removido ao desfazer: $error', name: 'argy.package');
    }
  }

  String _reasonOf(Object error) =>
      error is ArgyError ? error.message : 'Falha inesperada: $error';

  void _throwIfCancelled(DownloadCancelToken token) {
    if (token.isCancelled) throw DownloadCancelled(token.reason);
  }
}

typedef _ImportTrackOutcome = ({
  _Imported? imported,
  PackageDuplicateTrack? duplicate,
  String? audioHash,
});

final class _Imported {
  _Imported(this.id, this.audioPath);

  final String id;
  final String audioPath;
  String? coverPath;
  bool isInLibrary = false;
  String? filledEntryId;
}
