import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/downloads/download_job.dart';
import 'package:argy/domain/downloads/download_job_stage.dart';
import 'package:argy/services/download_job_repository_port.dart';

class InMemoryDownloadJobRepository implements DownloadJobRepositoryPort {
  final Map<String, DownloadJob> _jobs = {};
  final Map<String, List<DownloadAuditEvent>> _events = {};
  int _eventSequence = 0;
  DownloadJobStage? failingStage;

  @override
  Future<void> insertJob(DownloadJob job) async => _jobs[job.id] = job;

  @override
  Future<DownloadJob> getJob(String jobId) async =>
      _jobs[jobId] ??
      (throw ArgyNotFoundError("Download '$jobId' não encontrado."));

  @override
  Future<List<DownloadJob>> listJobs() async =>
      _jobs.values.toList().reversed.toList();

  @override
  Future<List<DownloadAuditEvent>> listEvents(String jobId) async =>
      _events[jobId] ?? const [];

  @override
  Future<void> updateStage(
    String jobId,
    DownloadJobStage stage,
    int progressPercent,
    String message,
    int nowEpochMs,
  ) async {
    if (stage == failingStage) {
      throw const ArgyPersistenceError('banco indisponível');
    }
    await _replace(
      jobId,
      stage: stage,
      progress: progressPercent,
      message: message,
    );
  }

  @override
  Future<void> updateProgress(
    String jobId,
    int progressPercent,
    int nowEpochMs,
  ) => _replace(jobId, progress: progressPercent);

  @override
  Future<void> recordTempVideo(
    String jobId,
    String path,
    int bytes,
    int nowEpochMs,
  ) => _replace(jobId, tempPath: path, tempBytes: bytes);

  @override
  Future<void> recordTempVideoDeleted(String jobId, int nowEpochMs) =>
      _replace(jobId, tempDeleted: true);

  @override
  Future<void> markCompleted(
    String jobId,
    String title,
    String author,
    String mediaId,
    int nowEpochMs,
  ) => _replace(
    jobId,
    stage: DownloadJobStage.completed,
    progress: 100,
    title: title,
    author: author,
    mediaId: mediaId,
    message: 'Concluído e indexado na biblioteca.',
  );

  @override
  Future<void> markFailed(String jobId, String message, int nowEpochMs) =>
      _replace(jobId, stage: DownloadJobStage.failed, message: message);

  @override
  Future<void> markCancelled(String jobId, String reason, int nowEpochMs) =>
      _replace(
        jobId,
        stage: DownloadJobStage.cancelled,
        message: reason,
        cancellation: reason,
      );

  @override
  Future<void> recordResultMedia(
    String jobId,
    String mediaId,
    int nowEpochMs,
  ) => _replace(jobId, mediaId: mediaId);

  @override
  Future<void> reopenJob(String jobId, String message, int nowEpochMs) =>
      _replace(
        jobId,
        stage: DownloadJobStage.queued,
        progress: 0,
        message: message,
        clearsCancellation: true,
      );

  @override
  Future<void> appendEvent(
    String jobId,
    DownloadJobStage stage,
    String message,
    int nowEpochMs,
  ) async {
    (_events[jobId] ??= []).add(
      DownloadAuditEvent(
        id: ++_eventSequence,
        jobId: jobId,
        stage: stage,
        message: message,
        createdAtEpochMs: nowEpochMs,
      ),
    );
  }

  Future<void> _replace(
    String jobId, {
    DownloadJobStage? stage,
    int? progress,
    String? message,
    String? tempPath,
    int? tempBytes,
    bool? tempDeleted,
    String? title,
    String? author,
    String? mediaId,
    String? cancellation,
    bool clearsCancellation = false,
  }) async {
    final old = await getJob(jobId);
    _jobs[jobId] = DownloadJob(
      id: old.id,
      sourceUrl: old.sourceUrl,
      sourceProvider: old.sourceProvider,
      title: title ?? old.title,
      author: author ?? old.author,
      audioFormat: old.audioFormat,
      bitrateKbps: old.bitrateKbps,
      manualCategory: old.manualCategory,
      stage: stage ?? old.stage,
      progressPercent: progress ?? old.progressPercent,
      tempVideoPath: tempPath ?? old.tempVideoPath,
      tempVideoBytes: tempBytes ?? old.tempVideoBytes,
      tempVideoDeleted: tempDeleted ?? old.tempVideoDeleted,
      statusMessage: message ?? old.statusMessage,
      cancellationReason: clearsCancellation
          ? null
          : cancellation ?? old.cancellationReason,
      resultMediaId: mediaId ?? old.resultMediaId,
      createdAtEpochMs: old.createdAtEpochMs,
      updatedAtEpochMs: old.updatedAtEpochMs,
    );
  }
}
