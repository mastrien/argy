import '../domain/appearance/argy_accent_color.dart';
import '../domain/settings/app_settings.dart';

abstract interface class AppSettingsPort {
  Future<AppSettings> loadAppSettings();

  /// Valida e grava pasta, formato e bitrate; devolve o que foi relido do
  /// banco. Não toca na cor de destaque (use `saveAccentColor`), para que uma
  /// cópia antiga em memória nunca a sobrescreva.
  Future<AppSettings> saveAppSettings(AppSettings settings);

  Future<void> saveAccentColor(ArgyAccentColor accentColor);
}
