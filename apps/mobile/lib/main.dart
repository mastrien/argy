import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';

import 'adapters/settings_backed_appearance_adapter.dart';
import 'adapters/shared_preferences_theme_mode_adapter.dart';
import 'adapters/sqlite/open_argy_database.dart';
import 'adapters/sqlite/sqlite_app_settings.dart';
import 'adapters/sqlite/sqlite_media_library.dart';
import 'adapters/sqlite/sqlite_playlist_library.dart';
import 'components/argy_mobile_app.dart';
import 'components/theme/appearance_controller.dart';
import 'domain/mobile_runtime_health.dart';
import 'services/argy_local_services.dart';

const String argyDatabaseFileName = 'argy.db';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final databasesPath = await getDatabasesPath();
  await bootstrapArgyApp(
    databaseFactory,
    '$databasesPath/$argyDatabaseFileName',
  );
}

Future<void> bootstrapArgyApp(
  DatabaseFactory factory,
  String databasePath,
) async {
  final database = await openArgyDatabase(factory, databasePath);
  final settings = SqliteAppSettings(database);
  final appearance = AppearanceController(
    SettingsBackedAppearanceAdapter(
      themeModeStore: SharedPreferencesThemeModeAdapter(),
      settings: settings,
    ),
  );
  // Restaurar antes do primeiro frame evita piscar o tema padrão.
  await appearance.restore();
  runApp(
    ArgyMobileApp(
      health: evaluateMobileRuntimeHealth(argyMobileAppVersion),
      appearance: appearance,
      services: ArgyLocalServices(
        media: SqliteMediaLibrary(database),
        playlists: SqlitePlaylistLibrary(database),
        settings: settings,
      ),
    ),
  );
}
