import 'package:flutter/material.dart';

import '../theme/argy_smooth_palette.dart';
import 'smooth_button.dart';

final class SmoothButtonColors {
  const SmoothButtonColors({
    required this.foreground,
    this.fill = const [Colors.transparent, Colors.transparent],
    this.border = Colors.transparent,
  });

  factory SmoothButtonColors.resolve(
    ArgySmoothPalette palette,
    SmoothButtonVariant variant, {
    required bool isEnabled,
  }) {
    if (!isEnabled) {
      return SmoothButtonColors(
        foreground: palette.mutedForeground.withValues(alpha: 0.6),
        fill: [palette.secondary, palette.secondary],
      );
    }
    return switch (variant) {
      SmoothButtonVariant.candy => SmoothButtonColors(
        foreground: palette.onBrand,
        fill: [palette.brand, palette.brandSecondary],
      ),
      SmoothButtonVariant.soft => SmoothButtonColors(
        foreground: palette.brandInk,
        fill: List.filled(2, palette.brand.withValues(alpha: 0.12)),
      ),
      SmoothButtonVariant.outline => SmoothButtonColors(
        foreground: palette.foreground,
        fill: [palette.card, palette.card],
        border: palette.border,
      ),
      SmoothButtonVariant.ghost => SmoothButtonColors(
        foreground: palette.foreground,
      ),
      SmoothButtonVariant.destructive => SmoothButtonColors(
        foreground: palette.destructiveFg,
        fill: [palette.destructive, palette.destructive],
      ),
    };
  }

  final Color foreground;
  final List<Color> fill;
  final Color border;

  BoxDecoration toDecoration(BorderRadius radius) => BoxDecoration(
    borderRadius: radius,
    border: Border.all(color: border),
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: fill,
    ),
  );
}
