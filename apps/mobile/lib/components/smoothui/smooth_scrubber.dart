import 'package:flutter/material.dart';

import '../../domain/playback/playback_progress.dart';
import '../theme/argy_smooth_palette.dart';

class SmoothScrubber extends StatefulWidget {
  const SmoothScrubber({
    required this.currentSeconds,
    required this.durationSeconds,
    required this.onSeek,
    this.minSeconds = 0,
    this.isEnabled = true,
    super.key,
  });

  final double minSeconds;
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

  // Depois de soltar, o controle fica no ponto escolhido até a posição
  // reproduzida chegar lá; sem isso ele pularia de volta ao valor antigo.
  double? _committedSeconds;

  @override
  void didUpdateWidget(SmoothScrubber oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentSeconds != widget.currentSeconds) {
      _committedSeconds = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = ArgySmoothPalette.of(context);
    final max = widget.durationSeconds.isFinite && widget.durationSeconds > 0
        ? widget.durationSeconds
        : 0.0;
    final min =
        widget.minSeconds.isFinite &&
            widget.minSeconds > 0 &&
            widget.minSeconds < max
        ? widget.minSeconds
        : 0.0;
    final position = _clampRange(
      _dragSeconds ?? _committedSeconds ?? widget.currentSeconds,
      min,
      max,
    );
    final canSeek = widget.isEnabled && max > min;
    return Row(
      children: [
        _buildTimestamp(position, palette),
        Expanded(
          child: Slider(
            min: min,
            max: max > min ? max : min + 1,
            value: position,
            activeColor: palette.brand,
            inactiveColor: palette.secondary,
            semanticFormatterCallback: formatDurationTimestamp,
            onChanged: canSeek
                ? (next) => setState(() => _dragSeconds = next)
                : null,
            onChangeEnd: canSeek
                ? (seconds) => _commitSeek(seconds, min, max)
                : null,
          ),
        ),
        _buildTimestamp(max, palette),
      ],
    );
  }

  double _clampRange(double seconds, double min, double max) {
    if (max <= min) return min;
    if (!seconds.isFinite) return min;
    return seconds.clamp(min, max).toDouble();
  }

  void _commitSeek(double seconds, double min, double max) {
    final target = _clampRange(seconds, min, max);
    setState(() {
      _dragSeconds = null;
      _committedSeconds = target;
    });
    widget.onSeek(target);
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
