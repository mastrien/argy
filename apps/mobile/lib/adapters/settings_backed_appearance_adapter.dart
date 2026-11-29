import '../domain/appearance/appearance_preferences.dart';
import '../services/app_settings_port.dart';
import '../services/appearance_preferences_port.dart';
import 'shared_preferences_theme_mode_adapter.dart';

final class SettingsBackedAppearanceAdapter
    implements AppearancePreferencesPort {
  const SettingsBackedAppearanceAdapter({
    required this._themeModeStore,
    required this._settings,
  });

  final SharedPreferencesThemeModeAdapter _themeModeStore;
  final AppSettingsPort _settings;

  @override
  Future<AppearancePreferences> loadAppearancePreferences() async {
    final themeMode = await _themeModeStore.loadThemeMode();
    final settings = await _settings.loadAppSettings();
    return AppearancePreferences(
      themeMode: themeMode,
      accentColor: settings.accentColor,
    );
  }

  @override
  Future<void> saveAppearancePreferences(
    AppearancePreferences preferences,
  ) async {
    await _themeModeStore.saveThemeMode(preferences.themeMode);
    await _settings.saveAccentColor(preferences.accentColor);
  }
}
