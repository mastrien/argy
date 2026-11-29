import 'package:flutter/material.dart';

import '../../domain/playback/playback_progress.dart';
import '../theme/argy_smooth_palette.dart';

enum SmoothProgressTone { brand, info, success, warning, destructive }

class SmoothProgressBar extends StatelessWidget {
  const SmoothProgressBar({
    this.value = 0,
    this.isIndeterminate = false,
    this.tone = SmoothProgressTone.brand,
    this.label,
    this.showPercentage = false,
    super.key,
  });

  final double value;
  final bool isIndeterminate;
  final SmoothProgressTone tone;
  final String? label;
  final bool showPercentage;

  @override
  Widget build(BuildContext context) {
    final palette = ArgySmoothPalette.of(context);
    final percentage = clampProgressPercentage(value);
    final fill = switch (tone) {
      SmoothProgressTone.brand => palette.brand,
      SmoothProgressTone.info => palette.blue,
      SmoothProgressTone.success => palette.green,
      SmoothProgressTone.warning => palette.amber,
      SmoothProgressTone.destructive => palette.destructive,
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (label != null || showPercentage) _buildHeader(percentage, palette),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            minHeight: 8,
            value: isIndeterminate ? null : percentage / 100,
            color: fill,
            backgroundColor: palette.secondary,
            semanticsLabel: label ?? 'Progresso',
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(int percentage, ArgySmoothPalette palette) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label ?? '',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: palette.foreground, fontSize: 12),
            ),
          ),
          if (showPercentage && !isIndeterminate)
            Text(
              '$percentage%',
              style: TextStyle(color: palette.mutedForeground, fontSize: 12),
            ),
        ],
      ),
    );
  }
}
