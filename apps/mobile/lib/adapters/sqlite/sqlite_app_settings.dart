import 'package:sqflite/sqflite.dart';

import '../../domain/appearance/argy_accent_color.dart';
import '../../domain/media/audio_output_format.dart';
import '../../domain/settings/app_settings.dart';
import '../../services/app_settings_port.dart';
import 'sqlite_failure_translation.dart';

final class SqliteAppSettings implements AppSettingsPort {
  const SqliteAppSettings(this._database);

  final Database _database;

  @override
  Future<AppSettings> loadAppSettings() =>
      guardSqliteOperation('Falha ao ler as configurações', () async {
        final rows = await _database.query('app_settings', where: 'id = 1');
        if (rows.isEmpty) return const AppSettings.initial();
        final row = rows.single;
        return AppSettings(
          outputDirectory: row['output_directory']! as String,
          defaultAudioFormat: AudioOutputFormat.parseStoredValue(
            row['default_audio_format']! as String,
          ),
          defaultBitrateKbps: row['default_bitrate_kbps']! as int,
          accentColor: ArgyAccentColor.parseStoredValue(
            row['accent_color'] as String?,
          ),
        );
      });

  @override
  Future<AppSettings> saveAppSettings(AppSettings settings) {
    final valid = validateAppSettings(settings);
    return guardSqliteOperation('Falha ao salvar as configurações', () async {
      await _database.update('app_settings', {
        'output_directory': valid.outputDirectory,
        'default_audio_format': valid.defaultAudioFormat.name,
        'default_bitrate_kbps': valid.defaultBitrateKbps,
      }, where: 'id = 1');
      return loadAppSettings();
    });
  }

  @override
  Future<void> saveAccentColor(ArgyAccentColor accentColor) =>
      guardSqliteOperation('Falha ao salvar a cor de destaque', () async {
        await _database.update('app_settings', {
          'accent_color': accentColor.name,
        }, where: 'id = 1');
      });
}
