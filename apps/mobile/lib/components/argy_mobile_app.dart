import 'package:flutter/material.dart';

import '../domain/appearance/appearance_preferences.dart';
import '../domain/mobile_runtime_health.dart';
import '../domain/navigation/mobile_navigation_section.dart';
import 'settings/appearance_settings_section.dart';
import 'shell/argy_mobile_shell.dart';
import 'shell/section_empty_state.dart';
import 'theme/appearance_controller.dart';
import 'theme/build_argy_theme.dart';

class ArgyMobileApp extends StatelessWidget {
  const ArgyMobileApp({
    required this.health,
    required this.appearance,
    super.key,
  });

  final MobileRuntimeHealth health;
  final AppearanceController appearance;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appearance,
      builder: (context, shell) {
        final preferences = appearance.preferences;
        return MaterialApp(
          title: health.appName,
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
    if (section == MobileNavigationSection.settings) {
      return AppearanceSettingsSection(
        controller: appearance,
        appVersion: health.appVersion,
      );
    }
    return SectionEmptyState(section: section);
  }
}
