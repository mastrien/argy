import 'package:sqflite/sqflite.dart';

import '../../domain/argy_error.dart';
import '../../domain/downloads/download_job.dart';
import '../../domain/downloads/download_job_stage.dart';
import '../../domain/media/audio_output_format.dart';
import '../../domain/media/media_category.dart';
import '../../domain/media/media_source_provider.dart';
import '../../services/download_job_repository_port.dart';
import 'sqlite_failure_translation.dart';

final class SqliteDownloadJobs implements DownloadJobRepositoryPort {
  const SqliteDownloadJobs(this._database);

  final Database _database;

  @override
  Future<void> insertJob(DownloadJob job) =>
      guardSqliteOperation('Falha ao registrar o download', () async {
        await _database.insert('download_jobs', {
          'id': job.id,
          'source_url': job.sourceUrl,
          'source_provider': job.sourceProvider.storedValue,
          'title': job.title,
          'author': job.author,
          'audio_format': job.audioFormat.name,
          'bitrate_kbps': job.bitrateKbps,
          'manual_category': job.manualCategory?.name,
          'stage': job.stage.storedValue,
          'progress_percent': job.progressPercent,
          'temp_video_deleted': 0,
          'status_message': job.statusMessage,
          'created_at_epoch_ms': job.createdAtEpochMs,
          'updated_at_epoch_ms': job.updatedAtEpochMs,
        });
      });

  @override
  Future<DownloadJob> getJob(String jobId) =>
      guardSqliteOperation('Falha ao ler o download', () async {
        final rows = await _database.query(
          'download_jobs',
          where: 'id = ?',
          whereArgs: [jobId],
        );
        if (rows.isEmpty) {
          throw ArgyNotFoundError("Download '$jobId' não encontrado.");
        }
        return _mapJob(rows.single);
      });

  @override
  Future<List<DownloadJob>> listJobs() =>
      guardSqliteOperation('Falha ao listar os downloads', () async {
        final rows = await _database.query(
          'download_jobs',
          orderBy: 'created_at_epoch_ms DESC, id DESC',
        );
        return rows.map(_mapJob).toList(growable: false);
      });

  @override
  Future<List<DownloadAuditEvent>> listEvents(String jobId) =>
      guardSqliteOperation('Falha ao ler a auditoria', () async {
        final rows = await _database.query(
          'download_job_events',
          where: 'job_id = ?',
          whereArgs: [jobId],
          orderBy: 'id ASC',
        );
        return rows
            .map(
              (row) => DownloadAuditEvent(
                id: row['id']! as int,
                jobId: row['job_id']! as String,
                stage: DownloadJobStage.parseStoredValue(
                  row['stage']! as String,
                ),
                message: row['message']! as String,
                createdAtEpochMs: row['created_at_epoch_ms']! as int,
              ),
            )
            .toList(growable: false);
      });

  @override
  Future<void> updateStage(
    String jobId,
    DownloadJobStage stage,
    int progressPercent,
    String message,
    int nowEpochMs,
  ) => _update(jobId, {
    'stage': stage.storedValue,
    'progress_percent': progressPercent,
    'status_message': message,
    'updated_at_epoch_ms': nowEpochMs,
  });

  @override
  Future<void> updateProgress(
    String jobId,
    int progressPercent,
    int nowEpochMs,
  ) => _update(jobId, {
    'progress_percent': progressPercent,
    'updated_at_epoch_ms': nowEpochMs,
  });

  @override
  Future<void> recordTempVideo(
    String jobId,
    String path,
    int bytes,
    int nowEpochMs,
  ) => _update(jobId, {
    'temp_video_path': path,
    'temp_video_bytes': bytes,
    'temp_video_deleted': 0,
    'updated_at_epoch_ms': nowEpochMs,
  });

  @override
  Future<void> recordTempVideoDeleted(String jobId, int nowEpochMs) => _update(
    jobId,
    {'temp_video_deleted': 1, 'updated_at_epoch_ms': nowEpochMs},
  );

  @override
  Future<void> markCompleted(
    String jobId,
    String title,
    String author,
    String mediaId,
    int nowEpochMs,
  ) => _update(jobId, {
    'stage': DownloadJobStage.completed.storedValue,
    'progress_percent': 100,
    'title': title,
    'author': author,
    'result_media_id': mediaId,
    'status_message': 'Concluído e indexado na biblioteca.',
    'updated_at_epoch_ms': nowEpochMs,
  });

  @override
  Future<void> markFailed(String jobId, String message, int nowEpochMs) =>
      _update(jobId, {
        'stage': DownloadJobStage.failed.storedValue,
        'status_message': message,
        'updated_at_epoch_ms': nowEpochMs,
      });

  @override
  Future<void> markCancelled(String jobId, String reason, int nowEpochMs) =>
      _update(jobId, {
        'stage': DownloadJobStage.cancelled.storedValue,
        'status_message': reason,
        'cancellation_reason': reason,
        'updated_at_epoch_ms': nowEpochMs,
      });

  @override
  Future<void> recordResultMedia(
    String jobId,
    String mediaId,
    int nowEpochMs,
  ) => _update(jobId, {
    'result_media_id': mediaId,
    'updated_at_epoch_ms': nowEpochMs,
  });

  @override
  Future<void> reopenJob(String jobId, String message, int nowEpochMs) =>
      _update(jobId, {
        'stage': DownloadJobStage.queued.storedValue,
        'progress_percent': 0,
        'status_message': message,
        'cancellation_reason': null,
        'updated_at_epoch_ms': nowEpochMs,
      });

  @override
  Future<void> appendEvent(
    String jobId,
    DownloadJobStage stage,
    String message,
    int nowEpochMs,
  ) => guardSqliteOperation('Falha ao gravar a auditoria', () async {
    await _database.insert('download_job_events', {
      'job_id': jobId,
      'stage': stage.storedValue,
      'message': message,
      'created_at_epoch_ms': nowEpochMs,
    });
  });

  Future<void> _update(String jobId, Map<String, Object?> values) =>
      guardSqliteOperation('Falha ao atualizar o download', () async {
        final affected = await _database.update(
          'download_jobs',
          values,
          where: 'id = ?',
          whereArgs: [jobId],
        );
        if (affected == 0) {
          throw ArgyNotFoundError("Download '$jobId' não encontrado.");
        }
      });
}

DownloadJob _mapJob(Map<String, Object?> row) => DownloadJob(
  id: row['id']! as String,
  sourceUrl: row['source_url']! as String,
  sourceProvider: MediaSourceProvider.parseStoredValue(
    row['source_provider']! as String,
  ),
  title: row['title']! as String,
  author: row['author']! as String,
  audioFormat: AudioOutputFormat.parseStoredValue(
    row['audio_format']! as String,
  ),
  bitrateKbps: row['bitrate_kbps']! as int,
  manualCategory: switch (row['manual_category']) {
    final String raw => MediaCategory.parseStoredValue(raw),
    _ => null,
  },
  stage: DownloadJobStage.parseStoredValue(row['stage']! as String),
  progressPercent: row['progress_percent']! as int,
  tempVideoPath: row['temp_video_path'] as String?,
  tempVideoBytes: row['temp_video_bytes'] as int?,
  tempVideoDeleted: (row['temp_video_deleted']! as int) == 1,
  statusMessage: row['status_message']! as String,
  cancellationReason: row['cancellation_reason'] as String?,
  resultMediaId: row['result_media_id'] as String?,
  createdAtEpochMs: row['created_at_epoch_ms']! as int,
  updatedAtEpochMs: row['updated_at_epoch_ms']! as int,
);
