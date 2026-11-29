import '../domain/appearance/appearance_preferences.dart';

/// Falhas de leitura ou escrita são lançadas como `ArgyPersistenceError`.
abstract interface class AppearancePreferencesPort {
  Future<AppearancePreferences> loadAppearancePreferences();

  Future<void> saveAppearancePreferences(AppearancePreferences preferences);
}
