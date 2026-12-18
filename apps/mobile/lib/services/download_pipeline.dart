import 'dart:async';

import '../domain/argy_error.dart';
import '../domain/downloads/audio_output_path.dart';
import '../domain/downloads/download_job.dart';
import '../domain/downloads/download_job_stage.dart';
import '../domain/downloads/download_source_detection.dart';
import '../domain/downloads/media_tool_arguments.dart';
import '../domain/media/empty_entry.dart';
import '../domain/media/media_item.dart';
import 'app_settings_port.dart';
import 'audio_hash_catalog.dart';
import 'download_cancel_token.dart';
import 'download_job_recorder.dart';
import 'download_source_acquirer.dart';
import 'download_workspace_port.dart';
import 'downloaded_source.dart';
import 'media_library_port.dart';
import 'media_tools_port.dart';
import 'retained_downloads.dart';
import 'retained_source_store.dart';

typedef IdFactory = String Function(String prefix);

typedef _ProducedAudio = ({
  String title,
  String author,
  String mediaId,
  String? completionMessage,
});

class DownloadPipeline {
  DownloadPipeline({
    required this._acquirer,
    required this._tools,
    required this._workspace,
    required this._library,
    required this._settings,
    required this._recorder,
    required this._retained,
    required this._newId,
    required this._clock,
    AudioHashCatalog? hashes,
  }) : _hashes =
           hashes ??
           AudioHashCatalog(
             library: _library,
             tools: _tools,
             fileSizeBytes: _workspace.fileSizeBytes,
           );

  final DownloadSourceAcquirer _acquirer;
  final MediaToolsPort _tools;
  final DownloadWorkspacePort _workspace;
  final MediaLibraryPort _library;
  final AppSettingsPort _settings;
  final DownloadJobRecorder _recorder;
  final RetainedSourceStore _retained;
  final IdFactory _newId;
  final EpochMsClock _clock;
  final AudioHashCatalog _hashes;

  /// Nunca lança: todo desfecho vira estado terminal gravado no job. O destino
  /// do temporário é resolvido antes do estado terminal: some no sucesso e fica
  /// só se o download estava completo.
  Future<void> run(DownloadJob job, DownloadCancelToken token) async {
    _ProducedAudio? completedMedia;
    String? terminalMessage;
    var cancelled = false;
    try {
      completedMedia = await _produceAudio(job, token);
    } on DownloadCancelled catch (stop) {
      cancelled = true;
      terminalMessage = stop.reason;
    } on Object catch (error) {
      // Um processo morto pelo cancelamento volta como erro de ferramenta.
      cancelled = token.isCancelled;
      terminalMessage = token.isCancelled
          ? token.reason
          : describeUnexpectedFailure(error);
      if (!cancelled) await _recordDiagnostics(job.id, error);
    }
    await _finish(job.id, completedMedia, terminalMessage, cancelled);
  }

  Future<void> _recordDiagnostics(String jobId, Object error) async {
    if (error is! ArgyToolExecutionError || error.diagnostics.isEmpty) return;
    try {
      await _recorder.note(
        jobId,
        DownloadJobStage.failed,
        'Diagnóstico:\n${error.diagnostics.join('\n')}',
      );
    } on ArgyError {
      return;
    }
  }

  // Falha de banco aqui não pode escapar para a fila; a recuperação na
  // próxima abertura do app encerra o job que ficar sem estado terminal.
  Future<void> _finish(
    String jobId,
    _ProducedAudio? media,
    String? message,
    bool cancelled,
  ) async {
    try {
      await _settleTemporaryVideo(jobId, succeeded: media != null);
    } on Object {
      // O estado terminal abaixo precisa ser gravado mesmo assim.
    }
    try {
      await _recordOutcome(jobId, media, message, cancelled);
    } on Object {
      return;
    }
  }

  Future<_ProducedAudio> _produceAudio(
    DownloadJob job,
    DownloadCancelToken token,
  ) async {
    await _recorder.enterStage(
      job.id,
      DownloadJobStage.validatingSource,
      10,
      'Validando origem da mídia.',
    );
    _throwIfCancelled(token);
    final existingBeforeDownload = await _findDuplicateByLink(job);
    if (existingBeforeDownload != null) {
      return (
        title: job.title,
        author: job.author,
        mediaId: existingBeforeDownload.id,
        completionMessage:
            'Link já existia na biblioteca ("${existingBeforeDownload.title}"); '
            'download ignorado.',
      );
    }
    final source = await _acquirer.acquire(job, token);
    _throwIfCancelled(token);
    final coverPath = source.coverPath ?? await _extractCover(job.id, source);
    _throwIfCancelled(token);
    final mediaId = _newId('media');
    final output = await _convert(job, source, coverPath, mediaId, token);
    _throwIfCancelled(token);
    try {
      final audioHash = await _hashes.hashFile(output, cancelToken: token);
      _throwIfCancelled(token);
      // Outro download concorrente do mesmo link pode ter concluído nesse meio-tempo.
      final concurrentDuplicate = await _findDuplicateByLink(job);
      if (concurrentDuplicate != null) {
        if (output != concurrentDuplicate.filePath) {
          await _workspace.deleteFile(output);
        }
        return (
          title: source.title,
          author: source.author,
          mediaId: concurrentDuplicate.id,
          completionMessage:
              'Link já existia na biblioteca ("${concurrentDuplicate.title}"); '
              'download ignorado.',
        );
      }
      // A capa precisa sair do staging antes de ele ser apagado.
      final persistentCover = coverPath == null
          ? null
          : await _workspace.persistCover(coverPath, mediaId);
      final storedId = await _store(
        job,
        NewMediaItemRecord(
          id: mediaId,
          title: source.title,
          author: source.author,
          sourceUrl: job.sourceUrl,
          sourceProvider: job.sourceProvider,
          durationSeconds: source.durationSeconds,
          manualCategory: job.manualCategory,
          audioFormat: job.audioFormat,
          bitrateKbps: job.bitrateKbps,
          filePath: output,
          coverArtPath: persistentCover,
          audioHash: audioHash,
          createdAtEpochMs: _clock(),
        ),
      );
      return (
        title: source.title,
        author: source.author,
        mediaId: storedId,
        completionMessage: null,
      );
    } on Object {
      await _workspace.deleteFile(output).catchError((Object _) {});
      rethrow;
    }
  }

  Future<MediaItem?> _findDuplicateByLink(DownloadJob job) async {
    final wantedKey = canonicalMediaSourceKey(
      job.sourceProvider,
      job.sourceUrl,
    );
    if (wantedKey == null) return null;
    final items = await _library.listMediaItems(const MediaLibraryFilter());
    for (final item in items) {
      if (!item.hasLocalAudio) continue;
      final itemKey = canonicalMediaSourceKey(
        item.sourceProvider,
        item.sourceUrl,
      );
      if (itemKey != wantedKey) continue;
      final size = await _workspace.fileSizeBytes(item.filePath);
      if (size != null && size > 0) return item;
    }
    return null;
  }

  /// Preenche a entrada que esperava este áudio ou cria a faixa.
  Future<String> _store(DownloadJob job, NewMediaItemRecord record) async {
    final entry = await _emptyEntryFor(job, record.durationSeconds, record);
    if (entry != null && await _library.fillEmptyEntry(entry.id, record)) {
      // Só depois de preencher: até lá, refazer o download é o certo. A
      // entrada já aponta para o arquivo, então uma falha aqui não sobe.
      await _recorder.mediaPending(job.id, entry.id).catchError((Object _) {});
      return entry.id;
    }
    await _recorder.mediaPending(job.id, record.id);
    await _library.insertMediaItem(record);
    return record.id;
  }

  Future<MediaItem?> _emptyEntryFor(
    DownloadJob job,
    int durationSeconds, [
    NewMediaItemRecord? record,
  ]) async => findEmptyEntry(
    await _library.listMediaItems(const MediaLibraryFilter()),
    sourceProvider: job.sourceProvider,
    sourceUrl: job.sourceUrl,
    durationSeconds: durationSeconds,
    audioHash: record?.audioHash,
  );

  Future<String?> _extractCover(String jobId, DownloadedSource source) =>
      _tools.extractFrameCover(
        source.videoPath,
        '${_workspace.stagingDirectoryFor(jobId)}/cover.jpg',
      );

  Future<String> _convert(
    DownloadJob job,
    DownloadedSource source,
    String? coverPath,
    String mediaId,
    DownloadCancelToken token,
  ) async {
    await _recorder.enterStage(
      job.id,
      DownloadJobStage.convertingAudio,
      70,
      'Extraindo áudio com ffmpeg.',
    );
    final settings = await _settings.loadAppSettings();
    final output = buildAudioOutputPath(
      outputDirectory: settings.outputDirectory,
      title: source.title,
      mediaId: mediaId,
      format: job.audioFormat,
    );
    await _workspace.ensureDirectory(settings.outputDirectory);
    // A faixa que já existe sem áudio empresta título e autor às tags.
    final entry = await _emptyEntryFor(job, source.durationSeconds);
    await _tools.convertToAudio(
      AudioConversionSpec(
        inputVideoPath: source.videoPath,
        outputAudioPath: output,
        coverJpgPath: coverPath,
        title: entry?.title ?? source.title,
        author: entry?.author ?? source.author,
        audioFormat: job.audioFormat,
        bitrateKbps: job.bitrateKbps,
      ),
      onProgress: (percent) => unawaited(
        _recorder.progress(job.id, 70 + (percent.clamp(0, 100) * 25) ~/ 100),
      ),
      cancelToken: token,
    );
    return output;
  }

  Future<void> _settleTemporaryVideo(
    String jobId, {
    required bool succeeded,
  }) async {
    if (!succeeded && await _retained.recall(jobId) != null) {
      return _recorder.note(
        jobId,
        DownloadJobStage.cleaningTempVideo,
        '$retainedVideoNote Use "Tentar novamente" ou "Apagar vídeo".',
      );
    }
    await _cleanupTemporaryVideo(jobId);
  }

  Future<void> _cleanupTemporaryVideo(String jobId) async {
    if (!await _workspace.stagingDirectoryExists(jobId)) return;
    // Apagar o arquivo vale mais que registrar a etapa: falha de banco aqui
    // não pode deixar o vídeo temporário no disco.
    await _recorder
        .enterStage(
          jobId,
          DownloadJobStage.cleaningTempVideo,
          95,
          'Apagando o vídeo temporário.',
        )
        .catchError((Object _) {});
    try {
      await _workspace.deleteStagingDirectory(jobId);
    } on Object catch (error) {
      return _recorder.note(
        jobId,
        DownloadJobStage.cleaningTempVideo,
        'Falha ao apagar o vídeo temporário: $error',
      );
    }
    await _recorder.tempVideoDeleted(jobId);
  }

  Future<void> _recordOutcome(
    String jobId,
    _ProducedAudio? media,
    String? message,
    bool cancelled,
  ) async {
    if (media != null) {
      return _recorder.completed(
        jobId,
        media.title,
        media.author,
        media.mediaId,
        completionMessage: media.completionMessage,
      );
    }
    final reason = message ?? 'Falha desconhecida.';
    if (cancelled) return _recorder.cancelled(jobId, reason);
    return _recorder.failed(jobId, reason);
  }

  void _throwIfCancelled(DownloadCancelToken token) {
    if (token.isCancelled) throw DownloadCancelled(token.reason);
  }
}
