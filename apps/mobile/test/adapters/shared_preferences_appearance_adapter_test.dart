import 'package:argy/adapters/shared_preferences_appearance_adapter.dart';
import 'package:argy/domain/appearance/argy_accent_color.dart';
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

  test('escolha gravada é relida por uma nova instância', () async {
    const chosen = AppearancePreferences(
      themeMode: ArgyThemeMode.light,
      accentColor: ArgyAccentColor.purple,
    );

    await SharedPreferencesAppearanceAdapter().saveAppearancePreferences(
      chosen,
    );
    final reloaded = await SharedPreferencesAppearanceAdapter()
        .loadAppearancePreferences();

    expect(reloaded, chosen);
  });

  test('armazenamento vazio devolve os padrões', () async {
    final loaded = await SharedPreferencesAppearanceAdapter()
        .loadAppearancePreferences();

    expect(loaded, const AppearancePreferences());
  });

  test('falhas da plataforma viram ArgyPersistenceError', () async {
    SharedPreferencesAsyncPlatform.instance = _BrokenPreferencesPlatform();
    final adapter = SharedPreferencesAppearanceAdapter();

    await expectLater(
      adapter.loadAppearancePreferences(),
      throwsA(isA<ArgyPersistenceError>()),
    );
    await expectLater(
      adapter.saveAppearancePreferences(const AppearancePreferences()),
      throwsA(isA<ArgyPersistenceError>()),
    );
  });
}
