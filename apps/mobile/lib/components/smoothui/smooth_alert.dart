import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/argy_smooth_palette.dart';

enum SmoothAlertVariant { info, success, warning, destructive }

class SmoothAlert extends StatelessWidget {
  const SmoothAlert({
    required this.title,
    this.description,
    this.action,
    this.variant = SmoothAlertVariant.info,
    super.key,
  });

  final String title;
  final String? description;
  final Widget? action;
  final SmoothAlertVariant variant;

  @override
  Widget build(BuildContext context) {
    final palette = ArgySmoothPalette.of(context);
    final (tone, ink, icon) = switch (variant) {
      SmoothAlertVariant.info => (
        palette.blue,
        palette.blueInk,
        LucideIcons.info,
      ),
      SmoothAlertVariant.success => (
        palette.green,
        palette.greenInk,
        LucideIcons.circleCheck,
      ),
      SmoothAlertVariant.warning => (
        palette.amber,
        palette.amberInk,
        LucideIcons.triangleAlert,
      ),
      SmoothAlertVariant.destructive => (
        palette.destructive,
        palette.destructiveInk,
        LucideIcons.circleAlert,
      ),
    };
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: tone.withValues(alpha: 0.1),
          border: Border.all(color: tone.withValues(alpha: 0.3)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: ink),
            const SizedBox(width: 10),
            Expanded(child: _buildBody(palette)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(ArgySmoothPalette palette) {
    final details = description;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            color: palette.foreground,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (details != null)
          Text(
            details,
            style: TextStyle(color: palette.mutedForeground, fontSize: 12),
          ),
        if (action != null)
          Padding(padding: const EdgeInsets.only(top: 8), child: action),
      ],
    );
  }
}
