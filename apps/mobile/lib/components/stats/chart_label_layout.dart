import 'dart:math';

import 'package:flutter/painting.dart';

import '../../domain/stats/listening_summary.dart';

const double _labelGap = 4;

/// Quais rótulos cabem sem se tocar. Mede o texto de verdade (fonte, tamanho e
/// ampliação do sistema) e, se não couber tudo, mostra um a cada `k` dos que
/// pediram rótulo, sempre incluindo o mais recente.
Set<int> visibleChartLabels(
  List<ChartBucket> buckets, {
  required double barWidth,
  required TextStyle style,
  required TextScaler textScaler,
  required TextDirection textDirection,
}) {
  final requested = [
    for (var i = 0; i < buckets.length; i++)
      if (buckets[i].showsLabel) i,
  ];
  if (requested.length <= 1) return requested.toSet();
  final widest = requested
      .map((i) => _measure(buckets[i].label, style, textScaler, textDirection))
      .reduce(max);
  var closestGap = buckets.length;
  for (var i = 1; i < requested.length; i++) {
    closestGap = min(closestGap, requested[i] - requested[i - 1]);
  }
  final room = closestGap * barWidth - _labelGap;
  final every = room <= 0 ? requested.length : max(1, (widest / room).ceil());
  return {for (var j = requested.length - 1; j >= 0; j -= every) requested[j]};
}

double _measure(
  String label,
  TextStyle style,
  TextScaler textScaler,
  TextDirection textDirection,
) {
  final painter = TextPainter(
    text: TextSpan(text: label, style: style),
    textDirection: textDirection,
    textScaler: textScaler,
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}
