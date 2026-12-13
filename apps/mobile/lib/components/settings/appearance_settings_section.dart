import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../domain/appearance/appearance_preferences.dart';
import '../../services/app_settings_port.dart';
import '../../services/audio_deduplication_service.dart';
import '../../services/listening_stats_port.dart';
import '../../services/media_library_port.dart';
import '../../services/music_package_services.dart';
import '../../services/sync/sync_runner.dart';
import '../sync/peer_download_scope.dart';
import '../sync/peer_tracks_screen.dart';
import '../deduplication/audio_deduplication_screen.dart';
import '../packages/music_packages_screen.dart';
import '../smoothui/smooth_alert.dart';
import '../update/update_check_tile.dart';
import '../update/update_controller.dart';
import '../smoothui/smooth_animated_tabs.dart';
import '../stats/listening_stats_screen.dart';
import '../sync/sync_screen.dart';
import '../theme/appearance_controller.dart';
import 'accent_color_picker.dart';
import 'app_settings_controller.dart';
import 'download_defaults_section.dart';

class AppearanceSettingsSection extends StatelessWidget {
  const AppearanceSettingsSection({
    required this.controller,
    required this.settings,
    required this.appVersion,
    required this.updates,
    required this.stats,
    required this.packages,
    required this.library,
    required this.appSettings,
    required this.deduplication,
    required this.sync,
    super.key,
  });

  final AppearanceController controller;
  final AppSettingsController settings;
  final String appVersion;
  final UpdateController updates;
  final ListeningStatsPort stats;
  final MusicPackageServices packages;
  final MediaLibraryPort library;
  final AppSettingsPort appSettings;
  final AudioDeduplicationService deduplication;
  final SyncRunner sync;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([controller, settings]),
      builder: (context, _) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (controller.errorMessage case final message?) ...[
            SmoothAlert(
              variant: SmoothAlertVariant.destructive,
              title: 'A aparência não foi persistida',
              description: message,
            ),
            const SizedBox(height: 16),
          ],
          const Text('Tema'),
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerLeft, child: _buildThemeTabs()),
          const SizedBox(height: 24),
          const Text('Cor de destaque'),
          const SizedBox(height: 8),
          AccentColorPicker(
            selected: controller.preferences.accentColor,
            onSelected: controller.selectAccentColor,
          ),
          const SizedBox(height: 24),
          if (settings.errorMessage case final message?) ...[
            SmoothAlert(
              variant: SmoothAlertVariant.destructive,
              title: 'As configurações não foram salvas',
              description: message,
            ),
            const SizedBox(height: 16),
          ],
          DownloadDefaultsSection(controller: settings),
          const SizedBox(height: 24),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(LucideIcons.chartColumn),
            title: const Text('Estatísticas de áudio'),
            subtitle: const Text('Tempo ouvido por dia, origem e faixa'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push<void>(
              context,
              MaterialPageRoute(
                builder: (context) => ListeningStatsScreen(stats: stats),
              ),
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(LucideIcons.package),
            title: const Text('Pacotes de música'),
            subtitle: const Text('Exportar e importar músicas em .zip'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push<void>(
              context,
              MaterialPageRoute(
                builder: (context) => MusicPackagesScreen(
                  packages: packages,
                  library: library,
                  settings: appSettings,
                ),
              ),
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(LucideIcons.copy),
            title: const Text('Deduplicar músicas'),
            subtitle: const Text('Encontrar e remover áudios repetidos'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push<void>(
              context,
              MaterialPageRoute(
                builder: (context) =>
                    AudioDeduplicationScreen(deduplication: deduplication),
              ),
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(LucideIcons.monitorSmartphone),
            title: const Text('Sincronizar com o computador'),
            subtitle: const Text('Biblioteca e playlists pela rede local'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push<void>(
              context,
              MaterialPageRoute(builder: (context) => SyncScreen(runner: sync)),
            ),
          ),
          if (PeerDownloadScope.maybeOf(context) case final downloader?)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(LucideIcons.arrowDownUp),
              title: const Text('Músicas em um só aparelho'),
              subtitle: const Text('Ver e baixar o que falta aqui'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (context) =>
                      PeerTracksScreen(downloader: downloader),
                ),
              ),
            ),
          const SizedBox(height: 24),
          UpdateCheckTile(controller: updates, currentVersion: appVersion),
          const SizedBox(height: 16),
          Text('Versão $appVersion'),
        ],
      ),
    );
  }

  Widget _buildThemeTabs() {
    return SmoothAnimatedTabs<ArgyThemeMode>(
      activeId: controller.preferences.themeMode,
      onChanged: controller.selectThemeMode,
      items: const [
        SmoothTabItem(
          id: ArgyThemeMode.dark,
          label: 'Escuro',
          icon: LucideIcons.moon,
        ),
        SmoothTabItem(
          id: ArgyThemeMode.light,
          label: 'Claro',
          icon: LucideIcons.sun,
        ),
      ],
    );
  }
}
