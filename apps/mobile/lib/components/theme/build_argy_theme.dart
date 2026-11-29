import 'package:flutter/material.dart';

import '../../domain/appearance/argy_accent_color.dart';
import 'argy_smooth_palette.dart';

ThemeData buildArgyTheme({
  required Brightness brightness,
  required ArgyAccentColor accent,
}) {
  final palette = ArgySmoothPalette.resolve(
    brightness: brightness,
    accent: accent,
  );
  return ThemeData(
    brightness: brightness,
    colorScheme: _buildColorScheme(brightness, palette),
    scaffoldBackgroundColor: palette.background,
    dividerColor: palette.border,
    navigationBarTheme: _buildNavigationBarTheme(palette),
    extensions: [palette],
  );
}

ColorScheme _buildColorScheme(
  Brightness brightness,
  ArgySmoothPalette palette,
) => ColorScheme.fromSeed(seedColor: palette.brand, brightness: brightness)
    .copyWith(
      primary: palette.brand,
      onPrimary: palette.onBrand,
      surface: palette.background,
      onSurface: palette.foreground,
      onSurfaceVariant: palette.mutedForeground,
      outline: palette.border,
      outlineVariant: palette.border,
      error: palette.destructive,
      onError: palette.destructiveFg,
    );

NavigationBarThemeData _buildNavigationBarTheme(ArgySmoothPalette palette) {
  Color colorFor(Set<WidgetState> states) =>
      states.contains(WidgetState.selected)
      ? palette.brandInk
      : palette.mutedForeground;

  return NavigationBarThemeData(
    height: 64,
    backgroundColor: palette.card,
    surfaceTintColor: Colors.transparent,
    indicatorColor: palette.brand.withValues(alpha: 0.15),
    iconTheme: WidgetStateProperty.resolveWith(
      (states) => IconThemeData(color: colorFor(states), size: 20),
    ),
    labelTextStyle: WidgetStateProperty.resolveWith(
      (states) => TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        color: colorFor(states),
      ),
    ),
  );
}
