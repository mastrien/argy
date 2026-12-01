import 'package:flutter/material.dart';

import '../../domain/stats/listening_summary.dart';
import '../theme/argy_smooth_palette.dart';

const double _chartHeight = 120;
const double _minVisibleBarHeight = 3;

/// Uma barra por período, na mesma escala; sem biblioteca de gráficos.
class ListeningBarChart extends StatelessWidget {
  const ListeningBarChart({required this.buckets, super.key});

  final List<ChartBucket> buckets;

  @override
  Widget build(BuildContext context) {
    final palette = ArgySmoothPalette.of(context);
    final peak = buckets.fold(
      0,
      (max, b) => b.listenedMs > max ? b.listenedMs : max,
    );
    return SizedBox(
      height: _chartHeight + 20,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final bucket in buckets)
            Expanded(child: _buildBar(palette, bucket, peak)),
        ],
      ),
    );
  }

  Widget _buildBar(ArgySmoothPalette palette, ChartBucket bucket, int peak) {
    final hasTime = bucket.listenedMs > 0;
    final height = hasTime
        ? (_chartHeight * bucket.listenedMs / peak).clamp(
            _minVisibleBarHeight,
            _chartHeight,
          )
        : 0.0;
    return Semantics(
      label: '${bucket.label}: ${formatListeningDuration(bucket.listenedMs)}',
      excludeSemantics: true,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Container(
            height: height,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              color: palette.brand,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(3),
              ),
            ),
          ),
          Container(height: 1, color: palette.border),
          SizedBox(
            height: 18,
            child: bucket.showsLabel
                ? Text(
                    bucket.label,
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                    style: TextStyle(
                      color: palette.mutedForeground,
                      fontSize: 10,
                    ),
                  )
                : null,
          ),
        ],
      ),
    );
  }
}
