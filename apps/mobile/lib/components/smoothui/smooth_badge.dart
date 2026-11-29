import 'package:flutter/material.dart';

import '../theme/argy_smooth_palette.dart';

enum SmoothBadgeVariant {
  neutral,
  secondary,
  outline,
  destructive,
  success,
  warning,
}

class SmoothBadge extends StatelessWidget {
  const SmoothBadge({
    required this.label,
    this.variant = SmoothBadgeVariant.neutral,
    super.key,
  });

  final String label;
  final SmoothBadgeVariant variant;

  @override
  Widget build(BuildContext context) {
    final palette = ArgySmoothPalette.of(context);
    final (fill, ink) = switch (variant) {
      SmoothBadgeVariant.neutral => (
        palette.primary,
        palette.primaryForeground,
      ),
      SmoothBadgeVariant.secondary => (
        palette.secondary,
        palette.mutedForeground,
      ),
      SmoothBadgeVariant.outline => (Colors.transparent, palette.foreground),
      SmoothBadgeVariant.destructive => (
        palette.destructive.withValues(alpha: 0.18),
        palette.destructiveInk,
      ),
      SmoothBadgeVariant.success => (
        palette.green.withValues(alpha: 0.15),
        palette.greenInk,
      ),
      SmoothBadgeVariant.warning => (
        palette.amber.withValues(alpha: 0.15),
        palette.amberInk,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: ShapeDecoration(
        color: fill,
        shape: StadiumBorder(
          side: variant == SmoothBadgeVariant.outline
              ? BorderSide(color: palette.border)
              : BorderSide.none,
        ),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: ink, fontSize: 11, fontWeight: FontWeight.w500),
      ),
    );
  }
}
