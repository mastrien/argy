import 'dart:async';
import 'dart:developer';

import '../domain/argy_error.dart';
import '../domain/downloads/audio_output_path.dart';
import '../domain/media/media_item.dart';
import '../domain/package/music_package_manifest.dart';
import 'app_settings_port.dart';
import 'audio_file_store_port.dart';
import 'download_cancel_token.dart';
import 'download_workspace_port.dart';
import 'media_library_port.dart';
import 'music_package_ports.dart';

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

final class PackageImportResult {
  const PackageImportResult({
    required this.importedCount,
    required this.failures,
    required this.wasCancelled,
  });

  final int importedCount;
  final List<PackageImportFailure> failures;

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
  });

  final MusicPackageReaderPort _reader;
  final MediaLibraryPort _library;
  final AppSettingsPort _settings;
  final AudioFileStorePort _files;
  final DownloadWorkspacePort _workspace;
  final PackageIdFactory _newId;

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
            alreadyInLibrary: existing.any((item) => _isSame(item, track)),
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
    try {
      for (var i = 0; i < chosen.length; i++) {
        _throwIfCancelled(cancelToken);
        onProgress?.call(i, chosen.length);
        final track = chosen[i];
        try {
          created.add(
            await _importOne(preview._contents, track, directory, cancelToken),
          );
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
        wasCancelled: false,
      );
    } on DownloadCancelled {
      await _rollBack(created);
      return PackageImportResult(
        importedCount: 0,
        failures: const [],
        wasCancelled: true,
      );
    }
  }

  Future<_Imported> _importOne(
    MusicPackageContents contents,
    PackageTrack track,
    String directory,
    DownloadCancelToken cancelToken,
  ) async {
    final mediaId = _newId('media');
    final audioPath = buildAudioOutputPath(
      outputDirectory: directory,
      title: track.title,
      mediaId: mediaId,
      format: track.audioFormat,
    );
    final imported = _Imported(mediaId, audioPath);
    try {
      await _extractAudio(contents, track, audioPath, cancelToken);
      imported.coverPath = await _extractCover(
        contents,
        track,
        mediaId,
        cancelToken,
      );
      await _library.insertMediaItem(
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
          manualCategory: track.isCategoryManual ? track.category : null,
          createdAtEpochMs: track.createdAtEpochMs,
        ),
      );
      imported.isInLibrary = true;
      return imported;
    } on Object {
      await _discard(imported);
      rethrow;
    }
  }

  // Escreve num arquivo escondido e só então dá o nome final: um app que morre
  // no meio não deixa um áudio pela metade na pasta de músicas.
  Future<void> _extractAudio(
    MusicPackageContents contents,
    PackageTrack track,
    String audioPath,
    DownloadCancelToken cancelToken,
  ) async {
    final temporary = importTempPathFor(audioPath);
    try {
      await contents.extractTo(
        track.audioEntry,
        temporary,
        cancelToken: cancelToken,
      );
      await _files.replace(temporary, audioPath);
    } on Object {
      await _files.deleteIfExists(temporary);
      rethrow;
    }
  }

  Future<String?> _extractCover(
    MusicPackageContents contents,
    PackageTrack track,
    String mediaId,
    DownloadCancelToken cancelToken,
  ) async {
    final entry = track.coverEntry;
    if (entry == null) return null;
    final staging = 'import-$mediaId';
    final source =
        '${_workspace.stagingDirectoryFor(staging)}/${entry.split('/').last}';
    try {
      await _workspace.ensureDirectory(_workspace.stagingDirectoryFor(staging));
      await contents.extractTo(entry, source, cancelToken: cancelToken);
      return await _workspace.persistCover(source, mediaId);
    } on ArgyInvalidInputError {
      // Uma capa ruim não impede a música.
      return null;
    } finally {
      await _workspace.deleteStagingDirectory(staging);
    }
  }

  Future<void> _rollBack(List<_Imported> created) async {
    for (final imported in created.reversed) {
      await _discard(imported);
    }
  }

  Future<void> _discard(_Imported imported) async {
    try {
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

  bool _isSame(MediaItem item, PackageTrack track) {
    final sameSource =
        track.sourceUrl.isNotEmpty &&
        item.sourceUrl == track.sourceUrl &&
        item.sourceProvider == track.sourceProvider;
    if (sameSource) return true;
    return item.title.toLowerCase() == track.title.toLowerCase() &&
        item.author.toLowerCase() == track.author.toLowerCase() &&
        (item.durationSeconds - track.durationSeconds).abs() <= 1;
  }

  String _reasonOf(Object error) =>
      error is ArgyError ? error.message : 'Falha inesperada: $error';

  void _throwIfCancelled(DownloadCancelToken token) {
    if (token.isCancelled) throw DownloadCancelled(token.reason);
  }
}

final class _Imported {
  _Imported(this.id, this.audioPath);

  final String id;
  final String audioPath;
  String? coverPath;
  bool isInLibrary = false;
}
