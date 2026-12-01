import '../media/audio_output_format.dart';
import '../media/media_category.dart';
import '../media/media_source_provider.dart';
import 'download_job_stage.dart';

final class DownloadJob {
  const DownloadJob({
    required this.id,
    required this.sourceUrl,
    required this.sourceProvider,
    required this.title,
    required this.author,
    required this.audioFormat,
    required this.bitrateKbps,
    required this.stage,
    required this.progressPercent,
    required this.tempVideoDeleted,
    required this.statusMessage,
    required this.createdAtEpochMs,
    required this.updatedAtEpochMs,
    this.manualCategory,
    this.tempVideoPath,
    this.tempVideoBytes,
    this.cancellationReason,
    this.resultMediaId,
  });

  final String id;
  final String sourceUrl;
  final MediaSourceProvider sourceProvider;
  final String title;
  final String author;
  final AudioOutputFormat audioFormat;
  final int bitrateKbps;
  final MediaCategory? manualCategory;
  final DownloadJobStage stage;
  final int progressPercent;
  final String? tempVideoPath;
  final int? tempVideoBytes;
  final bool tempVideoDeleted;
  final String statusMessage;
  final String? cancellationReason;
  final String? resultMediaId;
  final int createdAtEpochMs;
  final int updatedAtEpochMs;

  /// Falhou ou foi cancelado com o vídeo baixado ainda no disco.
  bool get hasRetainedVideo =>
      (stage == DownloadJobStage.failed ||
          stage == DownloadJobStage.cancelled) &&
      tempVideoPath != null &&
      !tempVideoDeleted;
}

final class DownloadAuditEvent {
  const DownloadAuditEvent({
    required this.id,
    required this.jobId,
    required this.stage,
    required this.message,
    required this.createdAtEpochMs,
  });

  final int id;
  final String jobId;
  final DownloadJobStage stage;
  final String message;
  final int createdAtEpochMs;
}
