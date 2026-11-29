import 'dart:io';

import 'package:argy/adapters/sqlite/open_argy_database.dart';
import 'package:argy/adapters/sqlite/sqlite_app_settings.dart';
import 'package:argy/domain/appearance/argy_accent_color.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/media/audio_output_format.dart';
import 'package:argy/domain/settings/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../support/open_test_database.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test('banco novo traz as configurações padrão', () async {
    final database = await openInMemoryArgyDatabase();
    addTearDown(database.close);

    final loaded = await SqliteAppSettings(database).loadAppSettings();

    expect(loaded, const AppSettings.initial());
  });

  test(
    'configurações gravadas sobrevivem a fechar e reabrir o arquivo',
    () async {
      final directory = Directory.systemTemp.createTempSync('argy-settings-');
      addTearDown(() => directory.deleteSync(recursive: true));
      final path = '${directory.path}/argy.db';

      final first = await openArgyDatabase(databaseFactoryFfi, path);
      final firstSettings = SqliteAppSettings(first);
      await firstSettings.saveAppSettings(
        const AppSettings(
          outputDirectory: '  /sdcard/Podcasts  ',
          defaultAudioFormat: AudioOutputFormat.opus,
          defaultBitrateKbps: 160,
          accentColor: ArgyAccentColor.pink,
        ),
      );
      await firstSettings.saveAccentColor(ArgyAccentColor.purple);
      await first.close();

      final second = await openArgyDatabase(databaseFactoryFfi, path);
      addTearDown(second.close);
      final reloaded = await SqliteAppSettings(second).loadAppSettings();

      expect(reloaded.outputDirectory, '/sdcard/Podcasts');
      expect(reloaded.defaultAudioFormat, AudioOutputFormat.opus);
      expect(reloaded.defaultBitrateKbps, 160);
      expect(reloaded.accentColor, ArgyAccentColor.purple);
    },
  );

  test(
    'salvar as configurações de download não altera a cor de destaque',
    () async {
      final database = await openInMemoryArgyDatabase();
      addTearDown(database.close);
      final settings = SqliteAppSettings(database);
      await settings.saveAccentColor(ArgyAccentColor.blue);

      final saved = await settings.saveAppSettings(
        const AppSettings.initial().copyWith(defaultBitrateKbps: 128),
      );

      expect(saved.accentColor, ArgyAccentColor.blue);
      expect(
        (await settings.loadAppSettings()).accentColor,
        ArgyAccentColor.blue,
      );
    },
  );

  test('rejeita pasta vazia e bitrate inválido sem gravar', () async {
    final database = await openInMemoryArgyDatabase();
    addTearDown(database.close);
    final settings = SqliteAppSettings(database);

    await expectLater(
      () => settings.saveAppSettings(
        const AppSettings.initial().copyWith(outputDirectory: '  '),
      ),
      throwsA(isA<ArgyInvalidInputError>()),
    );
    await expectLater(
      () => settings.saveAppSettings(
        const AppSettings.initial().copyWith(defaultBitrateKbps: 99),
      ),
      throwsA(isA<ArgyInvalidInputError>()),
    );
    expect(await settings.loadAppSettings(), const AppSettings.initial());
  });

  test(
    'migra app_settings antiga sem accent_color e reabrir é idempotente',
    () async {
      final directory = Directory.systemTemp.createTempSync('argy-legacy-');
      addTearDown(() => directory.deleteSync(recursive: true));
      final path = '${directory.path}/argy.db';
      final legacy = await databaseFactoryFfi.openDatabase(path);
      await legacy.execute('''
CREATE TABLE app_settings (
  id INTEGER PRIMARY KEY CHECK (id = 1),
  output_directory TEXT NOT NULL,
  default_audio_format TEXT NOT NULL,
  default_bitrate_kbps INTEGER NOT NULL
)''');
      await legacy.insert('app_settings', {
        'id': 1,
        'output_directory': '/legado',
        'default_audio_format': 'flac',
        'default_bitrate_kbps': 256,
      });
      await legacy.close();

      for (var attempt = 0; attempt < 2; attempt++) {
        final database = await openArgyDatabase(databaseFactoryFfi, path);
        final loaded = await SqliteAppSettings(database).loadAppSettings();
        expect(loaded.outputDirectory, '/legado');
        expect(loaded.defaultAudioFormat, AudioOutputFormat.flac);
        expect(loaded.accentColor, ArgyAccentColor.pink);
        await database.close();
      }
    },
  );

  test('valor inválido no banco vira ArgyPersistenceError', () async {
    final database = await openInMemoryArgyDatabase();
    addTearDown(database.close);
    await database.update('app_settings', {'default_audio_format': 'wav'});

    await expectLater(
      SqliteAppSettings(database).loadAppSettings(),
      throwsA(isA<ArgyPersistenceError>()),
    );
  });

  test('as tabelas de downloads existem desde já', () async {
    final database = await openInMemoryArgyDatabase();
    addTearDown(database.close);

    final tables = await database.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    );
    final indexes = await database.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'index'",
    );

    expect(
      tables.map((row) => row['name']),
      containsAll(['download_jobs', 'download_job_events']),
    );
    expect(
      indexes.map((row) => row['name']),
      contains('idx_download_jobs_created'),
    );
  });
}
