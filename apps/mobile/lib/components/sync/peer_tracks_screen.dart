import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../domain/sync/peer_difference.dart';
import '../../domain/sync/sync_library.dart';
import '../../services/sync/peer_downloader.dart';
import '../smoothui/smooth_alert.dart';
import 'peer_tracks_controller.dart';

/// Músicas presentes em um aparelho e ausentes no outro.
class PeerTracksScreen extends StatefulWidget {
  const PeerTracksScreen({required this.downloader, super.key});

  final PeerDownloader downloader;

  @override
  State<PeerTracksScreen> createState() => _PeerTracksScreenState();
}

class _PeerTracksScreenState extends State<PeerTracksScreen> {
  late final PeerTracksController _controller = PeerTracksController(
    widget.downloader,
  );

  @override
  void initState() {
    super.initState();
    unawaited(_controller.load());
  }

  @override
  void dispose() {
    _controller
      ..stopAfterCurrent()
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      // Encolhe em vez de cortar em telas estreitas.
      title: const FittedBox(
        fit: BoxFit.scaleDown,
        child: Text('Músicas em um só aparelho'),
      ),
      actions: [
        ListenableBuilder(
          listenable: _controller,
          builder: (context, _) => IconButton(
            tooltip: 'Atualizar',
            onPressed: _controller.isBusy ? null : _controller.load,
            icon: const Icon(LucideIcons.refreshCw),
          ),
        ),
      ],
    ),
    body: ListenableBuilder(
      listenable: _controller,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.all(16),
        children: _buildContent(context),
      ),
    ),
  );

  List<Widget> _buildContent(BuildContext context) {
    final difference = _controller.difference;
    return [
      if (_controller.errorMessage case final message?) ...[
        SmoothAlert(
          variant: SmoothAlertVariant.destructive,
          title: 'Não foi possível concluir',
          description: message,
        ),
        const SizedBox(height: 16),
      ],
      if (_controller.isLoading) const LinearProgressIndicator(),
      if (difference != null) ...[
        if (difference.unsyncedCount > 0) ...[
          SmoothAlert(
            variant: SmoothAlertVariant.warning,
            title: 'Falta sincronizar',
            description:
                'Faixas que o outro aparelho ainda não conhece: '
                '${difference.unsyncedCount}.',
          ),
          const SizedBox(height: 16),
        ],
        ..._buildOnComputer(context, difference),
        const SizedBox(height: 24),
        ..._buildOnlyHere(context, difference),
      ],
    ];
  }

  List<Widget> _buildOnComputer(
    BuildContext context,
    PeerDifference difference,
  ) {
    final tracks = difference.onlyOnComputer;
    return [
      Text(
        'Só no computador (${tracks.length})',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      if (tracks.isEmpty) const Text('Nada para baixar.'),
      if (_controller.downloadingId != null)
        OutlinedButton(
          onPressed: _controller.stopAfterCurrent,
          child: const Text('Parar depois desta faixa'),
        )
      else if (tracks.length > 1)
        FilledButton.icon(
          onPressed: _controller.isBusy ? null : _controller.downloadAll,
          icon: const Icon(LucideIcons.download),
          label: const Text('Baixar todas'),
        ),
      for (final track in tracks) _buildDownloadable(track),
    ];
  }

  Widget _buildDownloadable(SyncTrack track) {
    final isDownloading = _controller.downloadingId == track.id;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: isDownloading
          ? LinearProgressIndicator(value: _controller.progress)
          : Text(track.author, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: IconButton(
        tooltip: 'Baixar ${track.title}',
        onPressed: _controller.isBusy
            ? null
            : () => _controller.download(track.id),
        icon: const Icon(LucideIcons.download),
      ),
    );
  }

  List<Widget> _buildOnlyHere(
    BuildContext context,
    PeerDifference difference,
  ) => [
    Text(
      'Só neste aparelho (${difference.onlyHere.length})',
      style: Theme.of(context).textTheme.titleMedium,
    ),
    if (difference.onlyHere.isEmpty)
      const Text('O computador tem tudo o que está aqui.')
    else
      const Text(
        'Peça no computador; este aparelho envia enquanto o Argy estiver '
        'aberto nele.',
      ),
    for (final item in difference.onlyHere)
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          item.author,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
  ];
}
