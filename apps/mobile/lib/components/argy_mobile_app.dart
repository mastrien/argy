import 'dart:async';

import 'package:flutter/material.dart';

import '../domain/appearance/appearance_preferences.dart';
import '../domain/media/media_category.dart';
import '../domain/mobile_runtime_health.dart';
import '../domain/navigation/mobile_navigation_section.dart';
import '../services/argy_local_services.dart';
import 'downloads/downloads_section.dart';
import 'player/mini_player_track_mapper.dart';
import 'player/player_sheet.dart';
import 'update/update_notification_banner.dart';
import 'library/media_library_section.dart';
import 'library/playlists_section.dart';
import 'sync/peer_download_scope.dart';
import 'settings/app_settings_controller.dart';
import 'settings/appearance_settings_section.dart';
import 'shell/argy_mobile_shell.dart';
import 'theme/appearance_controller.dart';
import 'theme/build_argy_theme.dart';

class ArgyMobileApp extends StatefulWidget {
  const ArgyMobileApp({
    required this.health,
    required this.appearance,
    required this.services,
    super.key,
  });

  final MobileRuntimeHealth health;
  final AppearanceController appearance;
  final ArgyLocalServices services;

  @override
  State<ArgyMobileApp> createState() => _ArgyMobileAppState();
}

class _ArgyMobileAppState extends State<ArgyMobileApp> {
  late final AppSettingsController _settings = AppSettingsController(
    widget.services.settings,
  );

  @override
  void initState() {
    super.initState();
    _settings.load();
    unawaited(widget.services.updates.checkOnStartup());
  }

  @override
  void dispose() {
    _settings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.appearance,
      builder: (context, shell) {
        final preferences = widget.appearance.preferences;
        final app = MaterialApp(
          title: widget.health.appName,
          debugShowCheckedModeBanner: false,
          theme: buildArgyTheme(
            brightness: preferences.themeMode == ArgyThemeMode.dark
                ? Brightness.dark
                : Brightness.light,
            accent: preferences.accentColor,
          ),
          home: shell,
        );
        // Acima do navegador, para as telas empilhadas também alcançarem.
        final peer = widget.services.peer;
        return peer == null
            ? app
            : PeerDownloadScope(downloader: peer, child: app);
      },
      child: _buildShell(),
    );
  }

  Widget _buildShell() {
    final playback = widget.services.playback;
    return ListenableBuilder(
      listenable: playback,
      builder: (context, _) => ArgyMobileShell(
        sectionBuilder: _buildSection,
        track: miniPlayerTrackFrom(playback),
        onTogglePlay: playback.togglePlay,
        onOpenPlayer: () => showPlayerSheet(context, playback),
        banner: UpdateNotificationBanner(controller: widget.services.updates),
      ),
    );
  }

  Widget _buildSection(BuildContext context, MobileNavigationSection section) {
    final services = widget.services;
    return switch (section) {
      MobileNavigationSection.music => MediaLibrarySection(
        category: MediaCategory.music,
        library: services.media,
        playlists: services.playlists,
        playback: services.playback,
        metadata: services.metadata,
      ),
      MobileNavigationSection.podcasts => MediaLibrarySection(
        category: MediaCategory.podcast,
        library: services.media,
        playlists: services.playlists,
        playback: services.playback,
        metadata: services.metadata,
      ),
      MobileNavigationSection.playlists => PlaylistsSection(
        playlists: services.playlists,
        library: services.media,
        playback: services.playback,
      ),
      MobileNavigationSection.settings => AppearanceSettingsSection(
        controller: widget.appearance,
        settings: _settings,
        appVersion: widget.health.appVersion,
        updates: services.updates,
        stats: services.stats,
        packages: services.packages,
        library: services.media,
        appSettings: services.settings,
        deduplication: services.deduplication,
        sync: services.sync,
      ),
      MobileNavigationSection.downloads => DownloadsSection(
        queue: services.downloads,
      ),
    };
  }
}
