import '../domain/argy_error.dart';
import '../domain/downloads/download_job_stage.dart';
import 'download_job_repository_port.dart';

typedef EpochMsClock = int Function();

/// Grava estágio e evento de auditoria juntos, para a linha do tempo nunca
/// divergir do estado do job.
class DownloadJobRecorder {
  const DownloadJobRecorder(this._repository, this._clock);

  final DownloadJobRepositoryPort _repository;
  final EpochMsClock _clock;

  Future<void> enterStage(
    String jobId,
    DownloadJobStage stage,
    int progressPercent,
    String message,
  ) async {
    final now = _clock();
    await _repository.updateStage(jobId, stage, progressPercent, message, now);
    await _repository.appendEvent(jobId, stage, message, now);
  }

  Future<void> note(String jobId, DownloadJobStage stage, String message) =>
      _repository.appendEvent(jobId, stage, message, _clock());

  /// Progresso é cosmético e gravado sem esperar: uma falha aqui não pode
  /// derrubar o download nem virar erro não tratado.
  Future<void> progress(String jobId, int percent) async {
    try {
      await _repository.updateProgress(jobId, percent, _clock());
    } on ArgyError {
      return;
    }
  }

  Future<void> tempVideoSaved(
    String jobId,
    String path,
    int bytes,
    String message,
  ) async {
    final now = _clock();
    await _repository.recordTempVideo(jobId, path, bytes, now);
    await _repository.appendEvent(
      jobId,
      DownloadJobStage.downloadingTempVideo,
      message,
      now,
    );
  }

  Future<void> mediaPending(String jobId, String mediaId) =>
      _repository.recordResultMedia(jobId, mediaId, _clock());

  Future<void> tempVideoDeleted(String jobId) async {
    final now = _clock();
    await _repository.recordTempVideoDeleted(jobId, now);
    await _repository.appendEvent(
      jobId,
      DownloadJobStage.cleaningTempVideo,
      'Vídeo temporário apagado do disco com confirmação.',
      now,
    );
  }

  Future<void> completed(
    String jobId,
    String title,
    String author,
    String mediaId, {
    String? completionMessage,
  }) async {
    final now = _clock();
    await _repository.markCompleted(jobId, title, author, mediaId, now);
    await _repository.appendEvent(
      jobId,
      DownloadJobStage.completed,
      completionMessage ?? 'Áudio indexado na biblioteca SQLite.',
      now,
    );
  }

  Future<void> failed(String jobId, String message) async {
    final now = _clock();
    await _repository.markFailed(jobId, message, now);
    await _repository.appendEvent(jobId, DownloadJobStage.failed, message, now);
  }

  Future<void> reopened(String jobId, String message) async {
    final now = _clock();
    await _repository.reopenJob(jobId, message, now);
    await _repository.appendEvent(jobId, DownloadJobStage.queued, message, now);
  }

  Future<void> cancelled(String jobId, String reason) async {
    final now = _clock();
    await _repository.markCancelled(jobId, reason, now);
    await _repository.appendEvent(
      jobId,
      DownloadJobStage.cancelled,
      reason,
      now,
    );
  }
}
