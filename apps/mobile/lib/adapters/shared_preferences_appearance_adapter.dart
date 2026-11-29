import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/appearance/argy_accent_color.dart';
import '../domain/appearance/appearance_preferences.dart';
import '../domain/argy_error.dart';
import '../services/appearance_preferences_port.dart';

const String themeModeStorageKey = 'argy.mobile.themeMode';
const String accentColorStorageKey = 'argy.mobile.accentColor';

final class SharedPreferencesAppearanceAdapter
    implements AppearancePreferencesPort {
  SharedPreferencesAppearanceAdapter([SharedPreferencesAsync? preferences])
    : _preferences = preferences ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _preferences;

  @override
  Future<AppearancePreferences> loadAppearancePreferences() async {
    try {
      final themeMode = await _preferences.getString(themeModeStorageKey);
      final accent = await _preferences.getString(accentColorStorageKey);
      return AppearancePreferences(
        themeMode: ArgyThemeMode.parseStoredValue(themeMode),
        accentColor: ArgyAccentColor.parseStoredValue(accent),
      );
    } on PlatformException catch (error) {
      throw ArgyPersistenceError('Falha ao ler a aparência: ${error.message}');
    }
  }

  @override
  Future<void> saveAppearancePreferences(
    AppearancePreferences preferences,
  ) async {
    try {
      await _preferences.setString(
        themeModeStorageKey,
        preferences.themeMode.name,
      );
      await _preferences.setString(
        accentColorStorageKey,
        preferences.accentColor.name,
      );
    } on PlatformException catch (error) {
      throw ArgyPersistenceError(
        'Falha ao salvar a aparência: ${error.message}',
      );
    }
  }
}
