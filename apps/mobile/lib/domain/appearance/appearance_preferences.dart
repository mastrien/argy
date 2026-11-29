import 'argy_accent_color.dart';

enum ArgyThemeMode {
  dark,
  light;

  static ArgyThemeMode parseStoredValue(String? raw) =>
      values.asNameMap()[raw] ?? dark;
}

final class AppearancePreferences {
  const AppearancePreferences({
    this.themeMode = ArgyThemeMode.dark,
    this.accentColor = ArgyAccentColor.pink,
  });

  final ArgyThemeMode themeMode;
  final ArgyAccentColor accentColor;

  AppearancePreferences copyWith({
    ArgyThemeMode? themeMode,
    ArgyAccentColor? accentColor,
  }) => AppearancePreferences(
    themeMode: themeMode ?? this.themeMode,
    accentColor: accentColor ?? this.accentColor,
  );

  @override
  bool operator ==(Object other) =>
      other is AppearancePreferences &&
      other.themeMode == themeMode &&
      other.accentColor == accentColor;

  @override
  int get hashCode => Object.hash(themeMode, accentColor);
}
