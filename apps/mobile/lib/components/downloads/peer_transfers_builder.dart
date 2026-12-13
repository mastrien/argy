import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../domain/argy_error.dart';
import '../../domain/sync/peer_transfer.dart';
import '../../services/sync/peer_downloader.dart';
import '../sync/peer_download_scope.dart';

/// Entrega os cartões dos downloads do par, atualizados enquanto chegam: os em
/// andamento separados dos terminados, para ficarem à vista.
class PeerTransfersBuilder extends StatefulWidget {
  const PeerTransfersBuilder({required this.builder, super.key});

  final Widget Function(
    BuildContext context,
    List<Widget> running,
    List<Widget> finished,
  )
  builder;

  @override
  State<PeerTransfersBuilder> createState() => _PeerTransfersBuilderState();
}

class _PeerTransfersBuilderState extends State<PeerTransfersBuilder> {
  PeerDownloader? _downloader;
  StreamSubscription<void>? _changes;
  List<PeerTransfer> _transfers = const [];
  int _request = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final downloader = PeerDownloadScope.maybeOf(context);
    if (downloader == _downloader) return;
    _downloader = downloader;
    unawaited(_changes?.cancel());
    _changes = downloader?.changes.listen((_) => unawaited(_reload()));
    unawaited(_reload());
  }

  @override
  void dispose() {
    unawaited(_changes?.cancel());
    super.dispose();
  }

  Future<void> _reload() async {
    final downloader = _downloader;
    if (downloader == null) return;
    final request = ++_request;
    try {
      final transfers = await downloader.history.recent();
      if (!mounted || request != _request) return;
      setState(() => _transfers = transfers);
    } on ArgyError {
      // A fila de downloads continua visível sem este histórico.
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(
    context,
    _cards((status) => status == PeerTransferStatus.running),
    _cards((status) => status != PeerTransferStatus.running),
  );

  List<Widget> _cards(bool Function(PeerTransferStatus status) matches) => [
    for (final transfer in _transfers)
      if (matches(transfer.status)) _buildCard(transfer),
  ];

  Widget _buildCard(PeerTransfer transfer) => Card(
    key: ValueKey('peer-${transfer.id}'),
    margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
    child: ListTile(
      leading: Icon(switch (transfer.status) {
        PeerTransferStatus.running => LucideIcons.download,
        PeerTransferStatus.done => LucideIcons.circleCheck,
        PeerTransferStatus.failed => LucideIcons.circleX,
      }),
      title: Text(transfer.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: switch (transfer.status) {
        PeerTransferStatus.running => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Baixando do computador'),
            LinearProgressIndicator(
              value: _downloader?.activeProgress[transfer.id],
            ),
          ],
        ),
        PeerTransferStatus.done => const Text('Baixada do computador'),
        PeerTransferStatus.failed => Text(
          transfer.message ?? 'Não foi possível baixar do computador.',
        ),
      },
    ),
  );
}
