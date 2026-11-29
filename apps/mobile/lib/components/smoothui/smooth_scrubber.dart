import 'package:flutter/material.dart';

import '../../domain/playback/playback_progress.dart';
import '../theme/argy_smooth_palette.dart';

class SmoothScrubber extends StatefulWidget {
  const SmoothScrubber({
    required this.currentSeconds,
    required this.durationSeconds,
    required this.onSeek,
    this.isEnabled = true,
    super.key,
  });

  final double currentSeconds;
  final double durationSeconds;
  final ValueChanged<double> onSeek;
  final bool isEnabled;

  @override
  State<SmoothScrubber> createState() => _SmoothScrubberState();
}

class _SmoothScrubberState extends State<SmoothScrubber> {
  // Enquanto o dedo arrasta, a posição reproduzida não move o controle; o
  // seek só é emitido ao soltar.
  double? _dragSeconds;

  @override
  Widget build(BuildContext context) {
    final palette = ArgySmoothPalette.of(context);
    final duration =
        widget.durationSeconds.isFinite && widget.durationSeconds > 0
        ? widget.durationSeconds
        : 0.0;
    final position = clampPlaybackPosition(
      _dragSeconds ?? widget.currentSeconds,
      duration,
    );
    final canSeek = widget.isEnabled && duration > 0;
    return Row(
      children: [
        _buildTimestamp(position, palette),
        Expanded(
          child: Slider(
            max: duration > 0 ? duration : 1,
            value: position,
            activeColor: palette.brand,
            inactiveColor: palette.secondary,
            semanticFormatterCallback: formatDurationTimestamp,
            onChanged: canSeek
                ? (next) => setState(() => _dragSeconds = next)
                : null,
            onChangeEnd: canSeek ? _commitSeek : null,
          ),
        ),
        _buildTimestamp(duration, palette),
      ],
    );
  }

  void _commitSeek(double seconds) {
    setState(() => _dragSeconds = null);
    widget.onSeek(clampPlaybackPosition(seconds, widget.durationSeconds));
  }

  Widget _buildTimestamp(double seconds, ArgySmoothPalette palette) => Text(
    formatDurationTimestamp(seconds),
    style: TextStyle(
      color: palette.mutedForeground,
      fontSize: 11,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );
}
