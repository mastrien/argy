import 'package:flutter/material.dart';

import '../../domain/downloads/download_job.dart';
import '../../domain/downloads/download_job_stage.dart';
import '../smoothui/smooth_badge.dart';
import '../smoothui/smooth_progress_bar.dart';
import '../theme/argy_smooth_palette.dart';
import 'download_audit_timeline.dart';

class DownloadJobCard extends StatelessWidget {
  const DownloadJobCard({
    required this.job,
    required this.events,
    required this.isExpanded,
    required this.onToggleHistory,
    required this.onCancel,
    required this.onRetry,
    required this.onDiscardVideo,
    super.key,
  });

  final DownloadJob job;
  final List<DownloadAuditEvent> events;
  final bool isExpanded;
  final VoidCallback onToggleHistory;
  final VoidCallback onCancel;
  final VoidCallback onRetry;
  final VoidCallback onDiscardVideo;

  @override
  Widget build(BuildContext context) {
    final palette = ArgySmoothPalette.of(context);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(),
            const SizedBox(height: 8),
            if (!job.stage.isTerminal) ..._buildProgress(),
            Text(
              job.cancellationReason ?? job.statusMessage,
              style: TextStyle(color: palette.mutedForeground, fontSize: 12),
            ),
            ..._buildTempVideoLines(palette),
            _buildActions(),
            if (isExpanded) DownloadAuditTimeline(events: events),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Expanded(
          child: Text(
            job.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(width: 8),
        SmoothBadge(label: job.stage.label, variant: _badgeVariant()),
      ],
    );
  }

  SmoothBadgeVariant _badgeVariant() => switch (job.stage) {
    DownloadJobStage.completed => SmoothBadgeVariant.success,
    DownloadJobStage.failed => SmoothBadgeVariant.destructive,
    DownloadJobStage.cancelled => SmoothBadgeVariant.warning,
    _ => SmoothBadgeVariant.secondary,
  };

  List<Widget> _buildProgress() => [
    SmoothProgressBar(
      value: job.progressPercent.toDouble(),
      showPercentage: true,
      label: job.stage.label,
    ),
    const SizedBox(height: 8),
  ];

  List<Widget> _buildTempVideoLines(ArgySmoothPalette palette) {
    final path = job.tempVideoPath;
    if (path == null) return const [];
    final style = TextStyle(color: palette.mutedForeground, fontSize: 12);
    final size = job.tempVideoBytes;
    return [
      Text('Vídeo temporário: $path', style: style),
      if (size != null) Text('Tamanho: ${_formatBytes(size)}', style: style),
      Text(
        job.tempVideoDeleted
            ? 'Vídeo temporário apagado do disco.'
            : 'Vídeo temporário ainda no disco.',
        style: style,
      ),
    ];
  }

  Widget _buildActions() {
    // Quebra de linha: três botões não cabem lado a lado em telas estreitas.
    return Align(
      alignment: Alignment.centerRight,
      child: Wrap(
        alignment: WrapAlignment.end,
        children: [
          if (!job.stage.isTerminal)
            TextButton(onPressed: onCancel, child: const Text('Cancelar')),
          if (job.hasRetainedVideo) ...[
            TextButton(
              onPressed: onDiscardVideo,
              child: const Text('Apagar vídeo'),
            ),
            TextButton(
              onPressed: onRetry,
              child: const Text('Tentar novamente'),
            ),
          ],
          TextButton(
            onPressed: onToggleHistory,
            child: Text(isExpanded ? 'Ocultar histórico' : 'Ver histórico'),
          ),
        ],
      ),
    );
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
