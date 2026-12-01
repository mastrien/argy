import 'package:argy/adapters/sqlite/sqlite_app_settings.dart';
import 'package:argy/adapters/sqlite/sqlite_download_jobs.dart';
import 'package:argy/adapters/sqlite/sqlite_media_library.dart';
import 'package:argy/domain/downloads/download_job.dart';
import 'package:argy/domain/downloads/download_job_stage.dart';
import 'package:argy/domain/media/audio_output_format.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:argy/services/download_job_recorder.dart';
import 'package:argy/services/download_pipeline.dart';
import 'package:argy/services/download_queue.dart';
import 'package:argy/services/download_source_acquirer.dart';
import 'package:argy/services/drive_http_port.dart';
import 'package:argy/services/google_drive_video_fetcher.dart';
import 'package:argy/services/retained_downloads.dart';
import 'package:argy/services/retained_source_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fake_drive_http.dart';
import 'fake_media_tools.dart';
import 'in_memory_download_workspace.dart';
import 'open_test_database.dart';

/// Pipeline e fila de verdade sobre SQLite em memória; só as bordas (rede,
/// ferramentas nativas e disco) são simuladas.
class DownloadTestRig {
  DownloadTestRig._(this.database, this.drive);

  final Database database;
  final List<DriveHttpResponse> drive;
  final InMemoryDownloadWorkspace workspace = InMemoryDownloadWorkspace();
  late final FakeMediaTools tools = FakeMediaTools(workspace);
  late final SqliteDownloadJobs jobs = SqliteDownloadJobs(database);
  late final SqliteMediaLibrary media = SqliteMediaLibrary(database);
  late final SqliteAppSettings settings = SqliteAppSettings(database);
  late final FakeDriveHttp http = FakeDriveHttp(drive);
  int _clock = 1000;
  int _sequence = 0;

  static Future<DownloadTestRig> create({
    List<DriveHttpResponse> driveResponses = const [],
  }) async =>
      DownloadTestRig._(await openInMemoryArgyDatabase(), [...driveResponses]);

  int tick() => _clock += 10;

  String newId(String prefix) => '$prefix-${++_sequence}';

  late final DownloadJobRecorder recorder = DownloadJobRecorder(jobs, tick);

  late final RetainedSourceStore retainedSources = RetainedSourceStore(
    workspace,
  );

  late final DownloadPipeline pipeline = DownloadPipeline(
    acquirer: DownloadSourceAcquirer(
      tools: tools,
      driveFetcher: GoogleDriveVideoFetcher(
        () => http,
        workspace,
        wait: (_) async {},
      ),
      workspace: workspace,
      recorder: recorder,
      retained: retainedSources,
    ),
    tools: tools,
    workspace: workspace,
    library: media,
    settings: settings,
    recorder: recorder,
    retained: retainedSources,
    newId: newId,
    clock: tick,
  );

  late final DownloadQueue queue = DownloadQueue(
    repository: jobs,
    tools: tools,
    settings: settings,
    pipeline: pipeline,
    retained: RetainedDownloads(
      repository: jobs,
      workspace: workspace,
      recorder: recorder,
      store: retainedSources,
      library: media,
    ),
    recorder: recorder,
    newId: newId,
    clock: tick,
  );

  Future<DownloadJob> insertQueuedJob({
    String id = 'dl-x',
    MediaSourceProvider provider = MediaSourceProvider.youtube,
    String url = 'https://youtu.be/abc',
    AudioOutputFormat format = AudioOutputFormat.mp3,
  }) async {
    final job = DownloadJob(
      id: id,
      sourceUrl: url,
      sourceProvider: provider,
      title: 'Placeholder',
      author: 'Autor placeholder',
      audioFormat: format,
      bitrateKbps: 320,
      stage: DownloadJobStage.queued,
      progressPercent: 0,
      tempVideoDeleted: false,
      statusMessage: 'Na fila aguardando processamento.',
      createdAtEpochMs: tick(),
      updatedAtEpochMs: tick(),
    );
    await jobs.insertJob(job);
    return job;
  }

  Future<List<DownloadJobStage>> stagesOf(String jobId) async => [
    for (final event in await jobs.listEvents(jobId)) event.stage,
  ];

  Future<void> close() => database.close();
}
