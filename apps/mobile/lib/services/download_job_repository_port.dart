import '../domain/downloads/download_job.dart';
import '../domain/downloads/download_job_stage.dart';

abstract interface class DownloadJobRepositoryPort {
  Future<void> insertJob(DownloadJob job);

  Future<DownloadJob> getJob(String jobId);

  /// Mais novos primeiro.
  Future<List<DownloadJob>> listJobs();

  Future<List<DownloadAuditEvent>> listEvents(String jobId);

  Future<void> updateStage(
    String jobId,
    DownloadJobStage stage,
    int progressPercent,
    String message,
    int nowEpochMs,
  );

  Future<void> updateProgress(
    String jobId,
    int progressPercent,
    int nowEpochMs,
  );

  Future<void> recordTempVideo(
    String jobId,
    String path,
    int bytes,
    int nowEpochMs,
  );

  Future<void> recordTempVideoDeleted(String jobId, int nowEpochMs);

  Future<void> markCompleted(
    String jobId,
    String title,
    String author,
    String mediaId,
    int nowEpochMs,
  );

  Future<void> markFailed(String jobId, String message, int nowEpochMs);

  Future<void> markCancelled(String jobId, String reason, int nowEpochMs);

  /// Gravado antes de a mídia entrar na biblioteca, para um job interrompido
  /// não ser repetido se ela já estiver lá.
  Future<void> recordResultMedia(String jobId, String mediaId, int nowEpochMs);

  /// Volta o job à fila, sem o motivo do cancelamento anterior.
  Future<void> reopenJob(String jobId, String message, int nowEpochMs);

  Future<void> appendEvent(
    String jobId,
    DownloadJobStage stage,
    String message,
    int nowEpochMs,
  );
}
