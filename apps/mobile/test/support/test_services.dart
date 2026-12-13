import 'package:argy/components/player/playback_controller.dart';
import 'package:argy/services/sync/peer_downloader.dart';
import 'package:argy/services/argy_local_services.dart';
import 'package:argy/services/audio_deduplication_service.dart';
import 'package:argy/services/audio_hash_catalog.dart';
import 'package:argy/services/download_job_recorder.dart';
import 'package:argy/services/download_pipeline.dart';
import 'package:argy/services/download_queue.dart';
import 'package:argy/services/download_source_acquirer.dart';
import 'package:argy/services/google_drive_video_fetcher.dart';
import 'package:argy/services/media_metadata_editor.dart';
import 'package:argy/services/playback_interaction_recorder.dart';
import 'package:argy/services/playback_position_saver.dart';
import 'package:argy/services/retained_downloads.dart';
import 'package:argy/services/retained_source_store.dart';

import 'fake_audio_file_store.dart';
import 'fake_audio_player.dart';
import 'in_memory_listening_stats.dart';
import 'fake_update_ports.dart';
import 'fake_drive_http.dart';
import 'fake_media_tools.dart';
import 'fake_music_package_ports.dart';
import 'fake_sync_ports.dart';
import 'in_memory_download_job_repository.dart';
import 'in_memory_download_workspace.dart';
import 'in_memory_library_ports.dart';
import 'in_memory_playback_interactions.dart';

/// Serviços de tela com a fila de downloads real sobre portas em memória.
class TestServices {
  TestServices({InMemoryMediaLibrary? library, InMemoryAppSettings? settings})
    : library = library ?? InMemoryMediaLibrary(),
      settings = settings ?? InMemoryAppSettings() {
    int clock() => ++_tick;
    String newId(String prefix) => '$prefix-${++_sequence}';
    final recorder = DownloadJobRecorder(jobs, clock);
    final retainedSources = RetainedSourceStore(workspace);
    final pipeline = DownloadPipeline(
      acquirer: DownloadSourceAcquirer(
        tools: tools,
        driveFetcher: GoogleDriveVideoFetcher(() => drive, workspace),
        workspace: workspace,
        recorder: recorder,
        retained: retainedSources,
      ),
      tools: tools,
      workspace: workspace,
      library: this.library,
      settings: this.settings,
      recorder: recorder,
      retained: retainedSources,
      hashes: AudioHashCatalog(
        library: this.library,
        tools: tools,
        fileSizeBytes: audioFiles.sizeBytes,
      ),
      newId: newId,
      clock: clock,
    );
    queue = DownloadQueue(
      repository: jobs,
      tools: tools,
      settings: this.settings,
      pipeline: pipeline,
      retained: RetainedDownloads(
        repository: jobs,
        workspace: workspace,
        recorder: recorder,
        store: retainedSources,
        library: this.library,
      ),
      recorder: recorder,
      newId: newId,
      clock: clock,
    );
    playback = PlaybackController(
      player: player,
      saver: PlaybackPositionSaver(this.library),
      random: () => 0.5,
      interactions: interactionRecorder,
    );
    interactionRecorder.attach(playback);
  }

  PeerDownloader? peer;
  final InMemoryMediaLibrary library;
  final InMemoryAppSettings settings;
  final InMemoryDownloadJobRepository jobs = InMemoryDownloadJobRepository();
  final InMemoryDownloadWorkspace workspace = InMemoryDownloadWorkspace();
  final FakeAudioFileStore audioFiles = FakeAudioFileStore();
  final FakeDriveHttp drive = FakeDriveHttp(const []);
  late final FakeMediaTools tools = FakeMediaTools(workspace);
  late final DownloadQueue queue;
  final FakeAudioPlayer player = FakeAudioPlayer();
  final UpdateRig update = UpdateRig();
  final InMemoryPlaybackInteractions interactions =
      InMemoryPlaybackInteractions();
  late final PlaybackInteractionRecorder interactionRecorder =
      PlaybackInteractionRecorder(interactions);
  late final PlaybackController playback;
  int _tick = 0;
  int _sequence = 0;

  ArgyLocalServices get services => ArgyLocalServices(
    media: library,
    playlists: library,
    settings: settings,
    downloads: queue,
    playback: playback,
    updates: update.controller,
    metadata: MediaMetadataEditor(
      library: library,
      tools: tools,
      files: audioFiles,
    ),
    stats: InMemoryListeningStats(),
    sync: buildFakeSyncRunner(),
    interactions: interactions,
    peer: peer,
    packages: buildFakeMusicPackageServices(library, settings),
    deduplication: AudioDeduplicationService(
      library: library,
      playlists: library,
      tools: tools,
      files: audioFiles,
      workspace: workspace,
    ),
  );
}

ArgyLocalServices buildTestServices({
  InMemoryMediaLibrary? library,
  InMemoryAppSettings? settings,
  PeerDownloader? peer,
}) =>
    (TestServices(library: library, settings: settings)..peer = peer).services;
