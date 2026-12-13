import 'app_settings_port.dart';
import '../components/player/playback_controller.dart';
import '../components/update/update_controller.dart';
import 'audio_deduplication_service.dart';
import 'download_queue.dart';
import 'listening_stats_port.dart';
import 'media_library_port.dart';
import 'media_metadata_editor.dart';
import 'music_package_services.dart';
import 'playback_interaction_port.dart';
import 'playlist_library_port.dart';
import 'sync/peer_downloader.dart';
import 'sync/sync_runner.dart';

final class ArgyLocalServices {
  const ArgyLocalServices({
    required this.media,
    required this.playlists,
    required this.settings,
    required this.downloads,
    required this.playback,
    required this.updates,
    required this.metadata,
    required this.stats,
    required this.packages,
    required this.deduplication,
    required this.sync,
    this.interactions,
    this.peer,
  });

  final MediaLibraryPort media;
  final PlaylistLibraryPort playlists;
  final AppSettingsPort settings;
  final DownloadQueue downloads;
  final PlaybackController playback;
  final UpdateController updates;
  final MediaMetadataEditor metadata;
  final ListeningStatsPort stats;
  final MusicPackageServices packages;
  final AudioDeduplicationService deduplication;
  final SyncRunner sync;
  final PlaybackInteractionPort? interactions;
  final PeerDownloader? peer;
}
