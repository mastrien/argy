import 'package:flutter/material.dart';

import '../../domain/stats/listening_summary.dart';
import '../theme/argy_smooth_palette.dart';
import 'chart_label_layout.dart';

const double _chartHeight = 120;
const double _minVisibleBarHeight = 3;
const double _maxLabelWidth = 80;
const double _labelFontSize = 10;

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
    final scaler = MediaQuery.textScalerOf(context);
    return SizedBox(
      height: _chartHeight + scaler.scale(18) + 2,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final labels = visibleChartLabels(
            buckets,
            barWidth: constraints.maxWidth / buckets.length,
            style: const TextStyle(fontSize: _labelFontSize),
            textScaler: scaler,
            textDirection: Directionality.of(context),
          );
          return Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < buckets.length; i++)
                Expanded(
                  child: _buildBar(
                    context,
                    palette,
                    buckets[i],
                    peak,
                    showsLabel: labels.contains(i),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildBar(
    BuildContext context,
    ArgySmoothPalette palette,
    ChartBucket bucket,
    int peak, {
    required bool showsLabel,
  }) {
    // Com fonte ampliada o rótulo cresce; a altura reservada acompanha.
    final labelHeight = MediaQuery.textScalerOf(context).scale(18);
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
            height: labelHeight,
            // O rótulo pode ser mais largo que a barra; `visibleChartLabels`
            // tira os que encostariam no vizinho.
            child: showsLabel
                ? OverflowBox(
                    maxWidth: _maxLabelWidth,
                    child: Text(
                      bucket.label,
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        color: palette.mutedForeground,
                        fontSize: _labelFontSize,
                      ),
                    ),
                  )
                : null,
          ),
        ],
      ),
    );
  }
}
