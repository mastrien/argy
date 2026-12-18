import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import 'adapters/audio/argy_audio_handler.dart';
import 'adapters/audio/just_audio_player.dart';
import 'adapters/downloads/device_yt_dlp_installation.dart';
import 'adapters/downloads/github_yt_dlp_release_source.dart';
import 'adapters/downloads/io_drive_http_client.dart';
import 'adapters/downloads/local_download_workspace.dart';
import 'adapters/downloads/method_channel_download_keep_alive.dart';
import 'adapters/downloads/method_channel_media_tools.dart';
import 'adapters/media/local_audio_file_store.dart';
import 'adapters/package/file_picker_package_source.dart';
import 'adapters/package/zip_music_package_reader.dart';
import 'adapters/package/zip_music_package_writer.dart';
import 'adapters/settings_backed_appearance_adapter.dart';
import 'adapters/shared_preferences_theme_mode_adapter.dart';
import 'adapters/sqlite/open_argy_database.dart';
import 'adapters/sqlite/sqlite_app_settings.dart';
import 'adapters/sqlite/sqlite_download_jobs.dart';
import 'adapters/sqlite/sqlite_listening_stats.dart';
import 'adapters/sqlite/sqlite_media_library.dart';
import 'adapters/sqlite/sqlite_peer_transfers.dart';
import 'adapters/sqlite/sqlite_playback_interactions.dart';
import 'adapters/sqlite/sqlite_playlist_library.dart';
import 'adapters/sqlite/sqlite_sync_library.dart';
import 'adapters/sqlite/sqlite_sync_listening.dart';
import 'adapters/sync/file_sync_base_store.dart';
import 'adapters/sync/file_sync_pairing_store.dart';
import 'adapters/sync/io_sync_media_client.dart';
import 'adapters/sync/io_sync_server_client.dart';
import 'adapters/update/github_android_manifest_source.dart';
import 'adapters/update/http_apk_downloader.dart';
import 'adapters/update/method_channel_apk_installer.dart';
import 'adapters/update/sha256_file_checksum.dart';
import 'components/argy_mobile_app.dart';
import 'components/player/playback_controller.dart';
import 'components/update/update_controller.dart';
import 'components/theme/appearance_controller.dart';
import 'domain/media/media_item.dart';
import 'domain/mobile_runtime_health.dart';
import 'domain/package/music_package_manifest.dart';
import 'services/argy_local_services.dart';
import 'services/audio_deduplication_service.dart';
import 'services/audio_hash_catalog.dart';
import 'services/download_background_session.dart';
import 'services/download_keep_alive_port.dart';
import 'services/download_job_recorder.dart';
import 'services/download_pipeline.dart';
import 'services/download_queue.dart';
import 'services/music_package_exporter.dart';
import 'services/music_package_importer.dart';
import 'services/music_package_services.dart';
import 'services/download_source_acquirer.dart';
import 'services/google_drive_video_fetcher.dart';
import 'services/playback_interaction_recorder.dart';
import 'services/playback_position_saver.dart';
import 'services/yt_dlp_update_coordinator.dart';
import 'services/listening_time_tracker.dart';
import 'services/media_metadata_editor.dart';
import 'services/media_tools_port.dart';
import 'services/retained_downloads.dart';
import 'services/retained_source_store.dart';
import 'services/sync/peer_downloader.dart';
import 'services/sync/peer_serve_schedule.dart';
import 'services/sync/peer_uploader.dart';
import 'services/sync/sync_connection.dart';
import 'services/sync/sync_library_ports.dart';
import 'services/sync/sync_ports.dart';
import 'services/sync/sync_runner.dart';

const String argyDatabaseFileName = 'argy.db';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final databasesPath = await getDatabasesPath();
  final cache = await getTemporaryDirectory();
  final support = await getApplicationSupportDirectory();
  await discardLegacyStaging('${cache.path}/argy_staging');
  await bootstrapArgyApp(
    databaseFactory,
    '$databasesPath/$argyDatabaseFileName',
    workspace: LocalDownloadWorkspace(
      // Fora do cache: o Android não pode apagar um vídeo mantido.
      stagingRoot: '${support.path}/argy_staging',
      coversRoot: '${support.path}/covers',
    ),
    tools: MethodChannelMediaTools(
      ytDlpRuns: YtDlpUpdateCoordinator(
        source: GitHubYtDlpReleaseSource(),
        installation: DeviceYtDlpInstallation(),
      ),
    ),
    attachMediaSession: _attachAndroidMediaSession,
    peerServeEvery: peerServeInterval,
    keepAlive: MethodChannelDownloadKeepAlive(),
    // Fora do backup do Android (backup_rules.xml): guarda o token.
    syncPairings: FileSyncPairingStore('${support.path}/argy_sync'),
    syncBases: FileSyncBaseStore('${support.path}/argy_sync'),
    updates: UpdateController(
      currentVersion: argyMobileAppVersion,
      source: GitHubAndroidManifestSource(),
      downloader: HttpApkDownloader(
        directoryPath: '${cache.path}/argy_updates',
      ),
      checksum: const Sha256FileChecksum(),
      installer: MethodChannelApkInstaller(),
    ),
  );
}

// A v0.1.0 guardava os temporários no cache; o que ficou lá não é retomável.
Future<void> discardLegacyStaging(String path) async {
  try {
    await Directory(path).delete(recursive: true);
  } on FileSystemException {
    return;
  }
}

Future<void> bootstrapArgyApp(
  DatabaseFactory factory,
  String databasePath, {
  required LocalDownloadWorkspace workspace,
  required MediaToolsPort tools,
  required UpdateController updates,
  required DownloadKeepAlivePort keepAlive,
  required SyncPairingStorePort syncPairings,
  required SyncBaseStorePort syncBases,
  required Future<void> Function(PlaybackController playback)
  attachMediaSession,
  Duration? peerServeEvery,
}) async {
  final database = await openArgyDatabase(factory, databasePath);
  final settings = SqliteAppSettings(database);
  final media = SqliteMediaLibrary(database);
  final playlists = SqlitePlaylistLibrary(database);
  const files = LocalAudioFileStore();
  final hashes = AudioHashCatalog(
    library: media,
    tools: tools,
    fileSizeBytes: files.sizeBytes,
  );
  final downloads = _buildDownloadQueue(
    SqliteDownloadJobs(database),
    media,
    settings,
    workspace,
    tools,
    hashes,
  );
  final appearance = AppearanceController(
    SettingsBackedAppearanceAdapter(
      themeModeStore: SharedPreferencesThemeModeAdapter(),
      settings: settings,
    ),
  );
  // Restaurar antes do primeiro frame evita piscar o tema padrão.
  await appearance.restore();
  await downloads.recoverInterruptedJobs();
  final outputDirectory = (await settings.loadAppSettings()).outputDirectory;
  await files.deleteFilesWithPrefix(outputDirectory, importTempFilePrefix);
  final interactions = SqlitePlaybackInteractions(database);
  final interactionRecorder = PlaybackInteractionRecorder(interactions);
  final playback = PlaybackController(
    player: JustAudioPlayer(),
    saver: PlaybackPositionSaver(media),
    interactions: interactionRecorder,
  );
  interactionRecorder.attach(playback);
  final stats = SqliteListeningStats(database);
  final listening = ListeningTimeTracker(playback, stats)..start();
  AppLifecycleListener(onPause: () => unawaited(listening.flush()));
  await attachMediaSession(playback);
  final sync = _buildSync(
    database,
    syncPairings,
    syncBases,
    playback,
    listening,
    media,
  );
  final peerMedia = IoSyncMediaClient();
  final transfers = SqlitePeerTransfers(database);
  await transfers.recoverInterrupted();
  final peerDownloader = PeerDownloader(
    connection: sync.connection,
    client: sync.client,
    media: peerMedia,
    library: media,
    settings: settings,
    files: files,
    workspace: workspace,
    history: transfers,
    hashAudio: hashes.hashFile,
  );
  PeerUploader? peerUploader;
  if (peerServeEvery case final interval?) {
    peerUploader = PeerUploader(
      connection: sync.connection,
      media: peerMedia,
      library: media,
    );
    _servePeerRequests(peerUploader, interval);
  }
  // Vive enquanto o processo viver, cobrindo downloads e transferências do par.
  final background = DownloadBackgroundSession(
    downloads,
    keepAlive,
    peerDownloader: peerDownloader,
    peerUploader: peerUploader,
  )..start();
  AppLifecycleListener(onResume: background.refresh);
  runApp(
    ArgyMobileApp(
      health: evaluateMobileRuntimeHealth(argyMobileAppVersion),
      appearance: appearance,
      services: ArgyLocalServices(
        media: media,
        playlists: playlists,
        settings: settings,
        downloads: downloads,
        updates: updates,
        playback: playback,
        metadata: MediaMetadataEditor(
          library: media,
          tools: tools,
          files: files,
        ),
        stats: stats,
        interactions: interactions,
        sync: sync,
        peer: peerDownloader,
        packages: _buildPackageServices(media, settings, workspace, hashes),
        deduplication: AudioDeduplicationService(
          library: media,
          playlists: playlists,
          tools: tools,
          files: files,
          workspace: workspace,
        ),
      ),
    ),
  );
}

SyncRunner _buildSync(
  Database database,
  SyncPairingStorePort pairings,
  SyncBaseStorePort bases,
  PlaybackController playback,
  ListeningTimeTracker listening,
  SqliteMediaLibrary media,
) {
  final client = IoSyncServerClient();
  return SyncRunner(
    connection: SyncConnection(client: client, store: pairings),
    client: client,
    library: SqliteSyncLibrary(database),
    bases: bases,
    listening: SqliteSyncListening(database),
    beforeRead: () async {
      await playback.flushPosition();
      await listening.flush();
    },
    afterApply: (renames) async {
      // Antes do player: a troca na fila faz o contador gravar o acumulado.
      listening.adoptRenames(renames);
      await playback.adoptLibrary(
        renames,
        await media.listMediaItems(const MediaLibraryFilter()),
      );
    },
  );
}

/// Enquanto o app está na tela, atende o que o computador pedir.
void _servePeerRequests(PeerUploader uploader, Duration interval) {
  final schedule = PeerServeSchedule(uploader.serve, interval: interval)
    ..resume();
  AppLifecycleListener(onResume: schedule.resume, onHide: schedule.pause);
}

MusicPackageServices _buildPackageServices(
  SqliteMediaLibrary media,
  SqliteAppSettings settings,
  LocalDownloadWorkspace workspace,
  AudioHashCatalog hashes,
) {
  const files = LocalAudioFileStore();
  var sequence = 0;
  return MusicPackageServices(
    exporter: MusicPackageExporter(
      writer: const ZipMusicPackageWriter(),
      files: files,
      appVersion: argyMobileAppVersion,
    ),
    importer: MusicPackageImporter(
      reader: const ZipMusicPackageReader(),
      library: media,
      settings: settings,
      files: files,
      workspace: workspace,
      hashes: hashes,
      newId: (prefix) =>
          '$prefix-${DateTime.now().millisecondsSinceEpoch}-${++sequence}',
    ),
    picker: const FilePickerPackageSource(),
    files: files,
  );
}

DownloadQueue _buildDownloadQueue(
  SqliteDownloadJobs repository,
  SqliteMediaLibrary media,
  SqliteAppSettings settings,
  LocalDownloadWorkspace workspace,
  MediaToolsPort tools,
  AudioHashCatalog hashes,
) {
  int clock() => DateTime.now().millisecondsSinceEpoch;
  var sequence = 0;
  String newId(String prefix) => '$prefix-${clock()}-${++sequence}';
  final recorder = DownloadJobRecorder(repository, clock);
  final retainedSources = RetainedSourceStore(workspace);
  final pipeline = DownloadPipeline(
    acquirer: DownloadSourceAcquirer(
      tools: tools,
      driveFetcher: GoogleDriveVideoFetcher(IoDriveHttpClient.new, workspace),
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
    hashes: hashes,
    newId: newId,
    clock: clock,
  );
  return DownloadQueue(
    repository: repository,
    tools: tools,
    settings: settings,
    pipeline: pipeline,
    retained: RetainedDownloads(
      repository: repository,
      workspace: workspace,
      recorder: recorder,
      store: retainedSources,
      library: media,
    ),
    recorder: recorder,
    newId: newId,
    clock: clock,
  );
}

Future<void> _attachAndroidMediaSession(PlaybackController playback) async {
  await AudioService.init(
    builder: () => ArgyAudioHandler(playback),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'dev.mastrien.argy.playback',
      androidNotificationChannelName: 'Reprodução do Argy',
    ),
  );
}
