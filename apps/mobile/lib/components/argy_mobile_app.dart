import 'package:flutter/material.dart';

import '../domain/appearance/appearance_preferences.dart';
import '../domain/media/media_category.dart';
import '../domain/mobile_runtime_health.dart';
import '../domain/navigation/mobile_navigation_section.dart';
import '../services/argy_local_services.dart';
import 'downloads/downloads_section.dart';
import 'library/media_library_section.dart';
import 'library/playlists_section.dart';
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
        return MaterialApp(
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
      },
      child: ArgyMobileShell(sectionBuilder: _buildSection),
    );
  }

  Widget _buildSection(BuildContext context, MobileNavigationSection section) {
    final services = widget.services;
    return switch (section) {
      MobileNavigationSection.music => MediaLibrarySection(
        category: MediaCategory.music,
        library: services.media,
        playlists: services.playlists,
      ),
      MobileNavigationSection.podcasts => MediaLibrarySection(
        category: MediaCategory.podcast,
        library: services.media,
        playlists: services.playlists,
      ),
      MobileNavigationSection.playlists => PlaylistsSection(
        playlists: services.playlists,
      ),
      MobileNavigationSection.settings => AppearanceSettingsSection(
        controller: widget.appearance,
        settings: _settings,
        appVersion: widget.health.appVersion,
      ),
      MobileNavigationSection.downloads => DownloadsSection(
        queue: services.downloads,
      ),
    };
  }
}
