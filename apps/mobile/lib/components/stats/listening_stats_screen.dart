import 'package:flutter/material.dart';

import '../../domain/stats/listening_summary.dart';
import '../../services/listening_stats_port.dart';
import '../smoothui/smooth_alert.dart';
import '../smoothui/smooth_animated_tabs.dart';
import '../theme/argy_smooth_palette.dart';
import 'listening_bar_chart.dart';
import 'listening_stats_controller.dart';
import 'ranked_total_bars.dart';

class ListeningStatsScreen extends StatefulWidget {
  const ListeningStatsScreen({required this.stats, this.clock, super.key});

  final ListeningStatsPort stats;
  final DateTime Function()? clock;

  @override
  State<ListeningStatsScreen> createState() => _ListeningStatsScreenState();
}

class _ListeningStatsScreenState extends State<ListeningStatsScreen> {
  late final ListeningStatsController _controller = ListeningStatsController(
    widget.stats,
    clock: widget.clock,
  );

  @override
  void initState() {
    super.initState();
    _controller.load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Estatísticas de áudio'),
        actions: [
          IconButton(
            tooltip: 'Apagar histórico',
            icon: const Icon(Icons.delete_outline),
            onPressed: _confirmClear,
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildRangeTabs(),
            const SizedBox(height: 8),
            // Ao trocar de período o resumo antigo fica até a resposta chegar.
            if (_controller.isLoading && _controller.summary != null)
              const LinearProgressIndicator(key: ValueKey('stats-loading'))
            else
              const SizedBox(height: 4),
            const SizedBox(height: 12),
            ..._buildContent(),
          ],
        ),
      ),
    );
  }

  Widget _buildRangeTabs() => Align(
    alignment: Alignment.centerLeft,
    child: SmoothAnimatedTabs<StatsRange>(
      activeId: _controller.range,
      onChanged: _controller.selectRange,
      items: [
        for (final range in StatsRange.values)
          SmoothTabItem(id: range, label: range.label),
      ],
    ),
  );

  List<Widget> _buildContent() {
    if (_controller.errorMessage case final message?) {
      return [
        SmoothAlert(
          variant: SmoothAlertVariant.destructive,
          title: 'Não foi possível carregar',
          description: message,
        ),
      ];
    }
    final summary = _controller.summary;
    if (summary == null) {
      return const [Center(child: CircularProgressIndicator())];
    }
    if (summary.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 32),
          child: Text(
            _controller.isLoading
                ? 'Carregando...'
                : 'Nada ouvido neste período ainda.',
            textAlign: TextAlign.center,
          ),
        ),
      ];
    }
    return _buildSummary(summary);
  }

  List<Widget> _buildSummary(ListeningSummary summary) {
    final palette = ArgySmoothPalette.of(context);
    return [
      Text(
        formatListeningDuration(summary.totalMs),
        style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w600),
      ),
      Text(
        'em ${summary.activeDays} '
        '${summary.activeDays == 1 ? 'dia' : 'dias'} com reprodução',
        style: TextStyle(color: palette.mutedForeground),
      ),
      const SizedBox(height: 16),
      ListeningBarChart(buckets: summary.buckets),
      ..._section('Por origem', summary.byProvider),
      ..._section('Por categoria', summary.byCategory),
      ..._section('Mais ouvidas', summary.topTracks),
    ];
  }

  List<Widget> _section(String title, List<RankedTotal> totals) {
    if (totals.isEmpty) return const [];
    return [
      const SizedBox(height: 24),
      Semantics(
        header: true,
        child: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      ),
      const SizedBox(height: 4),
      RankedTotalBars(totals: totals),
    ];
  }

  Future<void> _confirmClear() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Apagar histórico?'),
        content: const Text(
          'O tempo ouvido registrado será apagado. As músicas e os '
          'podcasts não são afetados. O que se ouviu no computador pareado '
          'volta na próxima sincronização.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Apagar'),
          ),
        ],
      ),
    );
    if (confirmed == true) await _controller.clearHistory();
  }
}
