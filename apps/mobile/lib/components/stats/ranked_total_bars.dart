import 'package:flutter/material.dart';

import '../../domain/stats/listening_summary.dart';
import '../theme/argy_smooth_palette.dart';

/// Linhas com nome, tempo e uma barra proporcional ao maior valor.
class RankedTotalBars extends StatelessWidget {
  const RankedTotalBars({required this.totals, super.key});

  final List<RankedTotal> totals;

  @override
  Widget build(BuildContext context) {
    final palette = ArgySmoothPalette.of(context);
    final peak = totals.fold(
      0,
      (max, t) => t.listenedMs > max ? t.listenedMs : max,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [for (final total in totals) _buildRow(palette, total, peak)],
    );
  }

  // O tempo ocupa no máximo metade da linha e quebra se precisar: com fonte
  // grande, somar nome e tempo estouraria a largura.
  Widget _buildTitleRow(ArgySmoothPalette palette, String label, String time) {
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(width: 12),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth / 2),
            child: Text(
              time,
              textAlign: TextAlign.end,
              style: TextStyle(color: palette.mutedForeground),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRow(ArgySmoothPalette palette, RankedTotal total, int peak) {
    final duration = formatListeningDuration(total.listenedMs);
    final detail = total.detail;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Semantics(
        label: '${total.label}: $duration',
        child: ExcludeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildTitleRow(palette, total.label, duration),
              if (detail != null)
                Text(
                  detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.mutedForeground,
                    fontSize: 12,
                  ),
                ),
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: peak == 0 ? 0 : total.listenedMs / peak,
                  minHeight: 6,
                  color: palette.brand,
                  backgroundColor: palette.secondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
