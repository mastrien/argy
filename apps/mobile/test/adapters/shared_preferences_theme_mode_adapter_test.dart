import 'package:argy/adapters/shared_preferences_theme_mode_adapter.dart';
import 'package:argy/domain/appearance/appearance_preferences.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

base class _BrokenPreferencesPlatform extends InMemorySharedPreferencesAsync {
  _BrokenPreferencesPlatform() : super.empty();

  @override
  Future<String?> getString(String key, SharedPreferencesOptions options) =>
      throw PlatformException(code: 'io', message: 'sem leitura');

  @override
  Future<bool> setString(
    String key,
    String value,
    SharedPreferencesOptions options,
  ) => throw PlatformException(code: 'io', message: 'sem escrita');
}

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  test('tema gravado é relido por uma nova instância', () async {
    await SharedPreferencesThemeModeAdapter().saveThemeMode(
      ArgyThemeMode.light,
    );

    final reloaded = await SharedPreferencesThemeModeAdapter().loadThemeMode();

    expect(reloaded, ArgyThemeMode.light);
  });

  test('armazenamento vazio devolve o tema escuro', () async {
    final loaded = await SharedPreferencesThemeModeAdapter().loadThemeMode();

    expect(loaded, ArgyThemeMode.dark);
  });

  test('falhas da plataforma viram ArgyPersistenceError', () async {
    SharedPreferencesAsyncPlatform.instance = _BrokenPreferencesPlatform();
    final adapter = SharedPreferencesThemeModeAdapter();

    await expectLater(
      adapter.loadThemeMode(),
      throwsA(isA<ArgyPersistenceError>()),
    );
    await expectLater(
      adapter.saveThemeMode(ArgyThemeMode.light),
      throwsA(isA<ArgyPersistenceError>()),
    );
  });
}
