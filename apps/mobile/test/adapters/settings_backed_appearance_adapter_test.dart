import 'package:argy/adapters/settings_backed_appearance_adapter.dart';
import 'package:argy/adapters/shared_preferences_theme_mode_adapter.dart';
import 'package:argy/domain/appearance/argy_accent_color.dart';
import 'package:argy/domain/appearance/appearance_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../support/in_memory_library_ports.dart';

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  test('tema vem das preferências e a cor vem das configurações', () async {
    final settings = InMemoryAppSettings();
    final adapter = SettingsBackedAppearanceAdapter(
      themeModeStore: SharedPreferencesThemeModeAdapter(),
      settings: settings,
    );

    await adapter.saveAppearancePreferences(
      const AppearancePreferences(
        themeMode: ArgyThemeMode.light,
        accentColor: ArgyAccentColor.green,
      ),
    );
    final reloaded = await SettingsBackedAppearanceAdapter(
      themeModeStore: SharedPreferencesThemeModeAdapter(),
      settings: settings,
    ).loadAppearancePreferences();

    expect(settings.stored.accentColor, ArgyAccentColor.green);
    expect(reloaded.themeMode, ArgyThemeMode.light);
    expect(reloaded.accentColor, ArgyAccentColor.green);
  });
}
