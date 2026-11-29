import 'package:argy/domain/appearance/argy_accent_color.dart';
import 'package:argy/domain/appearance/appearance_preferences.dart';
import 'package:argy/domain/appearance/oklch_color.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('converte oklch para sRGB nos pontos de referência', () {
    expect(OklchColor.white.toArgb32(), 0xFFFFFFFF);
    expect(const OklchColor(0, 0, 0).toArgb32(), 0xFF000000);
    expect(
      const OklchColor(0.627955, 0.257683, 29.2339).toArgb32(),
      0xFFFF0000,
    );
    expect(
      const OklchColor(0.866440, 0.294827, 142.4953).toArgb32(),
      0xFF00FF00,
    );
    expect(
      const OklchColor(0.452014, 0.313214, 264.052).toArgb32(),
      0xFF0000FF,
    );
  });

  test('padrão é tema escuro com destaque rosa', () {
    const preferences = AppearancePreferences();

    expect(preferences.themeMode, ArgyThemeMode.dark);
    expect(preferences.accentColor, ArgyAccentColor.pink);
  });

  test('valores gravados válidos são lidos e os demais caem no padrão', () {
    expect(ArgyThemeMode.parseStoredValue('light'), ArgyThemeMode.light);
    expect(ArgyThemeMode.parseStoredValue('sepia'), ArgyThemeMode.dark);
    expect(ArgyThemeMode.parseStoredValue(null), ArgyThemeMode.dark);
    expect(ArgyAccentColor.parseStoredValue('blue'), ArgyAccentColor.blue);
    expect(ArgyAccentColor.parseStoredValue('teal'), ArgyAccentColor.pink);
    expect(ArgyAccentColor.parseStoredValue(null), ArgyAccentColor.pink);
  });
}
