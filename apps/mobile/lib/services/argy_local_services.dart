import 'app_settings_port.dart';
import 'download_queue.dart';
import 'media_library_port.dart';
import 'playlist_library_port.dart';

final class ArgyLocalServices {
  const ArgyLocalServices({
    required this.media,
    required this.playlists,
    required this.settings,
    required this.downloads,
  });

  final MediaLibraryPort media;
  final PlaylistLibraryPort playlists;
  final AppSettingsPort settings;
  final DownloadQueue downloads;
}
