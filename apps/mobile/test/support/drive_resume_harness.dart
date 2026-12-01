import 'package:argy/services/download_cancel_token.dart';
import 'package:argy/services/google_drive_fetch_outcome.dart';
import 'package:argy/services/google_drive_video_fetcher.dart';

import 'drive_resume_fixtures.dart';
import 'fake_drive_http.dart';
import 'in_memory_download_workspace.dart';

/// Busca no Drive com as esperas e as repetições registradas.
class DriveResumeHarness {
  final InMemoryDownloadWorkspace workspace = InMemoryDownloadWorkspace();
  final List<Duration> waits = [];
  final List<(int, int)> retries = [];
  final List<int> progress = [];

  Future<GoogleDriveFetchOutcome> fetch(
    FakeDriveHttp http, {
    DownloadCancelToken? token,
    Future<void> Function(Duration)? wait,
    Duration stallLimit = driveStallLimit,
  }) =>
      GoogleDriveVideoFetcher(
        () => http,
        workspace,
        wait: wait ?? (delay) async => waits.add(delay),
        stallLimit: stallLimit,
      ).fetch(
        driveResumeUrl,
        driveResumeTempPath,
        cancelToken: token ?? DownloadCancelToken(),
        onProgress: progress.add,
        onRetry: (attempt, bytes) async => retries.add((attempt, bytes)),
      );
}
