import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../domain/media/audio_duplicate_group.dart';
import '../../domain/media/media_duration_label.dart';
import '../../domain/media/media_item.dart';
import '../../services/audio_deduplication_service.dart';
import '../media/media_cover_thumbnail.dart';
import '../smoothui/smooth_alert.dart';
import '../smoothui/smooth_button.dart';
import '../theme/argy_smooth_palette.dart';
import 'audio_deduplication_controller.dart';

class AudioDeduplicationScreen extends StatefulWidget {
  const AudioDeduplicationScreen({required this.deduplication, super.key});

  final AudioDeduplicationService deduplication;

  @override
  State<AudioDeduplicationScreen> createState() =>
      _AudioDeduplicationScreenState();
}

class _AudioDeduplicationScreenState extends State<AudioDeduplicationScreen> {
  late final AudioDeduplicationController _controller =
      AudioDeduplicationController(widget.deduplication);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) => PopScope(
        canPop: !_controller.isBusy,
        child: Scaffold(
          appBar: AppBar(title: const Text('Deduplicar músicas')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Compara os links de origem (YouTube e Google Drive) das '
                'músicas salvas para encontrar cópias repetidas, mesmo vindas '
                'de playlists ou formatos diferentes.',
              ),
              const SizedBox(height: 16),
              SmoothButton(
                label: 'Verificar duplicatas',
                icon: LucideIcons.search,
                isLoading: _controller.isBusy,
                onPressed: _controller.isBusy ? null : _controller.startScan,
              ),
              const SizedBox(height: 16),
              if (_controller.isBusy) _buildBusy(),
              if (_controller.outcome case final outcome?)
                _buildOutcome(outcome),
              if (_controller.scanResult case final result?
                  when result.groups.isNotEmpty)
                ..._buildResults(result),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBusy() {
    final progress = _controller.progress;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_controller.busyLabel ?? ''),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            key: const ValueKey('dedup-progress'),
            value: progress == null || progress.total == 0
                ? null
                : progress.done / progress.total,
          ),
          if (progress != null) Text('${progress.done} de ${progress.total}'),
          TextButton(
            onPressed: _controller.cancel,
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );
  }

  Widget _buildOutcome(DeduplicationOutcome outcome) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: SmoothAlert(
        variant: switch (outcome.kind) {
          DeduplicationOutcomeKind.success => SmoothAlertVariant.success,
          DeduplicationOutcomeKind.warning => SmoothAlertVariant.warning,
          DeduplicationOutcomeKind.error => SmoothAlertVariant.destructive,
        },
        title: outcome.title,
        description: outcome.lines.join('\n'),
        action: TextButton(
          onPressed: _controller.dismissOutcome,
          child: const Text('Fechar'),
        ),
      ),
    );
  }

  List<Widget> _buildResults(AudioDeduplicationScanResult result) {
    return [
      for (final group in result.groups) _buildGroupCard(group),
      const SizedBox(height: 8),
      SmoothButton(
        label: 'Remover duplicatas (${result.duplicateItemCount})',
        icon: LucideIcons.trash2,
        variant: SmoothButtonVariant.destructive,
        onPressed: _controller.isBusy
            ? null
            : () => _confirmRemoval(result.duplicateItemCount),
      ),
    ];
  }

  Widget _buildGroupCard(AudioDuplicateGroup group) {
    final palette = ArgySmoothPalette.of(context);
    final selectedId = _controller.selectedKeptIdFor(group);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Text(
                'Escolha qual cópia manter (${group.items.length} iguais)',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            for (final item in group.items)
              _buildGroupItem(
                palette,
                group,
                item,
                isKept: item.id == selectedId,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildGroupItem(
    ArgySmoothPalette palette,
    AudioDuplicateGroup group,
    MediaItem item, {
    required bool isKept,
  }) {
    final subtitle = [
      if (item.author.isNotEmpty) item.author,
      item.audioFormat.name.toUpperCase(),
      formatMediaDurationLabel(item.durationSeconds),
      isKept ? 'Manter' : 'Será removida',
    ].join(' • ');
    return ListTile(
      key: ValueKey('dedup-option-${item.id}'),
      leading: MediaCoverThumbnail(
        title: item.title,
        category: item.category,
        coverArtPath: item.coverArtPath,
        size: MediaCoverSize.sm,
      ),
      title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: Icon(
        isKept ? LucideIcons.circleCheck : LucideIcons.circle,
        color: isKept ? palette.brand : palette.mutedForeground,
      ),
      onTap: _controller.isBusy
          ? null
          : () => _controller.selectKept(group.sourceKey, item.id),
    );
  }

  Future<void> _confirmRemoval(int count) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remover músicas duplicadas?'),
        content: Text(
          'Serão removidas $count cópias extras. As playlists serão '
          'atualizadas para apontar para as músicas mantidas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          SmoothButton(
            label: 'Confirmar remoção',
            variant: SmoothButtonVariant.destructive,
            size: SmoothButtonSize.sm,
            onPressed: () => Navigator.pop(dialogContext, true),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _controller.removeSelectedDuplicates();
  }
}
