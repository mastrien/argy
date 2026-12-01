import 'dart:async';

import '../domain/argy_error.dart';
import '../domain/downloads/download_job.dart';
import '../domain/downloads/audio_output_path.dart';
import '../domain/downloads/download_job_stage.dart';
import '../domain/downloads/download_source_detection.dart';
import '../domain/media/media_source_provider.dart';
import 'download_cancel_token.dart';
import 'download_job_recorder.dart';
import 'download_workspace_port.dart';
import 'downloaded_source.dart';
import 'google_drive_fetch_outcome.dart';
import 'google_drive_video_fetcher.dart';
import 'media_tools_port.dart';
import 'retained_source_store.dart';

const String driveBaseUrl = 'https://drive.google.com';

/// Etapa de aquisição: devolve o vídeo temporário ou lança `DownloadCancelled`
/// (origem rejeitada) / `ArgyError` (falha).
class DownloadSourceAcquirer {
  const DownloadSourceAcquirer({
    required this._tools,
    required this._driveFetcher,
    required this._workspace,
    required this._recorder,
    required this._retained,
    this._driveBase = driveBaseUrl,
  });

  final MediaToolsPort _tools;
  final GoogleDriveVideoFetcher _driveFetcher;
  final DownloadWorkspacePort _workspace;
  final DownloadJobRecorder _recorder;
  final RetainedSourceStore _retained;
  final String _driveBase;

  Future<DownloadedSource> acquire(
    DownloadJob job,
    DownloadCancelToken token,
  ) async {
    final kept = await _retained.recall(job.id);
    if (kept != null) return _reuse(job, kept);
    return switch (job.sourceProvider) {
      MediaSourceProvider.youtube => _acquireYoutube(job, token),
      MediaSourceProvider.googleDrive => _acquireDrive(job, token),
    };
  }

  Future<DownloadedSource> _reuse(
    DownloadJob job,
    DownloadedSource kept,
  ) async {
    await _recorder.note(
      job.id,
      DownloadJobStage.downloadingTempVideo,
      'Reaproveitando o vídeo temporário já baixado.',
    );
    // A falha anterior pode ter sido justamente na inspeção.
    return job.sourceProvider == MediaSourceProvider.googleDrive
        ? _inspectDriveVideo(job.id, kept)
        : kept;
  }

  Future<DownloadedSource> _acquireYoutube(
    DownloadJob job,
    DownloadCancelToken token,
  ) async {
    await _recorder.enterStage(
      job.id,
      DownloadJobStage.downloadingTempVideo,
      25,
      'Baixando o áudio do YouTube (arquivo temporário)...',
    );
    if (token.isCancelled) throw DownloadCancelled(token.reason);
    final downloaded = await _tools.downloadYoutubeTempVideo(
      job.sourceUrl,
      _workspace.stagingDirectoryFor(job.id),
      onProgress: (percent) => _reportProgress(job.id, percent),
      cancelToken: token,
    );
    await _recorder.tempVideoSaved(
      job.id,
      downloaded.videoPath,
      downloaded.bytes,
      'Vídeo temporário salvo (${downloaded.bytes} bytes).',
    );
    final source = DownloadedSource(
      videoPath: downloaded.videoPath,
      title: downloaded.title.trim().isEmpty ? job.title : downloaded.title,
      author: downloaded.author.trim().isEmpty ? job.author : downloaded.author,
      durationSeconds: downloaded.durationSeconds,
      coverPath: downloaded.coverJpgPath,
    );
    await _retained.remember(job.id, source);
    return source;
  }

  Future<DownloadedSource> _acquireDrive(
    DownloadJob job,
    DownloadCancelToken token,
  ) async {
    final fileId = extractGoogleDriveFileId(job.sourceUrl);
    final tempPath =
        '${_workspace.stagingDirectoryFor(job.id)}/drive_$fileId.mp4';
    await _recorder.enterStage(
      job.id,
      DownloadJobStage.downloadingTempVideo,
      25,
      'Validando e baixando vídeo público do Drive...',
    );
    final outcome = await _driveFetcher.fetch(
      Uri.parse('$_driveBase/uc?export=download&id=$fileId'),
      tempPath,
      cancelToken: token,
      onProgress: (percent) => _reportProgress(job.id, percent),
      onRetry: (attempt, bytes) => _recorder.note(
        job.id,
        DownloadJobStage.downloadingTempVideo,
        'Conexão interrompida após $bytes bytes. Tentativa $attempt em andamento.',
      ),
    );
    switch (outcome) {
      case GoogleDriveRejectedNonVideo(:final reason):
        throw DownloadCancelled(token.isCancelled ? token.reason : reason);
      case GoogleDriveVideoDownloaded():
        return _storeDriveVideo(job, tempPath, outcome, token);
    }
  }

  Future<DownloadedSource> _storeDriveVideo(
    DownloadJob job,
    String tempPath,
    GoogleDriveVideoDownloaded downloaded,
    DownloadCancelToken token,
  ) async {
    // Cancelar fecha a conexão, que pode "terminar bem" com o vídeo pela
    // metade quando o tamanho não é conhecido.
    if (token.isCancelled && !downloaded.isSizeVerified) {
      throw DownloadCancelled(token.reason);
    }
    final scanNote = downloaded.confirmedVirusScan
        ? ' após confirmação de vírus'
        : '';
    await _recorder.tempVideoSaved(
      job.id,
      tempPath,
      downloaded.bytesWritten,
      'Vídeo temporário salvo$scanNote (${downloaded.bytesWritten} bytes).',
    );
    final fileName = downloaded.fileName;
    final source = DownloadedSource(
      videoPath: tempPath,
      title: fileName == null ? job.title : titleFromVideoFileName(fileName),
      author: 'Google Drive',
      durationSeconds: 0,
    );
    // Marcado antes da inspeção: se o ffprobe falhar, o vídeo continua útil.
    await _retained.remember(job.id, source);
    // Só depois de marcado: cancelar não descarta um download completo.
    if (token.isCancelled) throw DownloadCancelled(token.reason);
    return _inspectDriveVideo(job.id, source);
  }

  Future<DownloadedSource> _inspectDriveVideo(
    String jobId,
    DownloadedSource source,
  ) async {
    final inspection = await _tools.inspectVideo(source.videoPath);
    if (!inspection.hasVideoStream) {
      await _retained.forget(jobId);
      throw const DownloadCancelled(
        'Download cancelado: o arquivo baixado do Drive não possui trilha de vídeo.',
      );
    }
    return DownloadedSource(
      videoPath: source.videoPath,
      title: source.title,
      author: source.author,
      durationSeconds: inspection.durationSeconds,
    );
  }

  void _reportProgress(String jobId, int percent) {
    unawaited(
      _recorder.progress(jobId, 25 + (percent.clamp(0, 100) * 35) ~/ 100),
    );
  }
}

String describeUnexpectedFailure(Object error) => switch (error) {
  ArgyError(:final message) => message,
  _ => 'Falha inesperada no download: $error',
};
