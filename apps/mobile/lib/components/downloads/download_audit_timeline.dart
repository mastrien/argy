import 'package:flutter/material.dart';

import '../../domain/downloads/download_job.dart';
import '../theme/argy_smooth_palette.dart';

class DownloadAuditTimeline extends StatelessWidget {
  const DownloadAuditTimeline({required this.events, super.key});

  final List<DownloadAuditEvent> events;

  @override
  Widget build(BuildContext context) {
    final palette = ArgySmoothPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final event in events)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text(
              '${_clock(event.createdAtEpochMs)}  ${event.stage.label}: '
              '${event.message}',
              style: TextStyle(color: palette.mutedForeground, fontSize: 12),
            ),
          ),
      ],
    );
  }

  String _clock(int epochMs) {
    final time = DateTime.fromMillisecondsSinceEpoch(epochMs);
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
  }
}
