import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../services/sync/peer_downloader.dart';
import 'peer_download_scope.dart';

/// Manda reler quando o áudio de uma faixa chega, venha o pedido de onde vier:
/// a lista aberta não pode seguir com a entrada antiga.
class PeerDownloadReload extends StatefulWidget {
  const PeerDownloadReload({
    required this.onCompleted,
    required this.child,
    super.key,
  });

  final VoidCallback onCompleted;
  final Widget child;

  @override
  State<PeerDownloadReload> createState() => _PeerDownloadReloadState();
}

class _PeerDownloadReloadState extends State<PeerDownloadReload> {
  PeerDownloader? _downloader;
  StreamSubscription<String>? _completed;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final downloader = PeerDownloadScope.maybeOf(context);
    if (downloader == _downloader) return;
    _downloader = downloader;
    unawaited(_completed?.cancel());
    _completed = downloader?.completed.listen((_) => widget.onCompleted());
  }

  @override
  void dispose() {
    unawaited(_completed?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
