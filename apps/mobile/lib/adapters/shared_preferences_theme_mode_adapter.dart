import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/appearance/appearance_preferences.dart';
import '../domain/argy_error.dart';

const String themeModeStorageKey = 'argy.mobile.themeMode';

// A cor de destaque mora no SQLite (`app_settings.accent_color`), como no
// Desktop; aqui fica só o tema, que não existe no esquema do Desktop.
final class SharedPreferencesThemeModeAdapter {
  SharedPreferencesThemeModeAdapter([SharedPreferencesAsync? preferences])
    : _preferences = preferences ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _preferences;

  Future<ArgyThemeMode> loadThemeMode() async {
    try {
      final raw = await _preferences.getString(themeModeStorageKey);
      return ArgyThemeMode.parseStoredValue(raw);
    } on PlatformException catch (error) {
      throw ArgyPersistenceError('Falha ao ler o tema: ${error.message}');
    }
  }

  Future<void> saveThemeMode(ArgyThemeMode themeMode) async {
    try {
      await _preferences.setString(themeModeStorageKey, themeMode.name);
    } on PlatformException catch (error) {
      throw ArgyPersistenceError('Falha ao salvar o tema: ${error.message}');
    }
  }
}
