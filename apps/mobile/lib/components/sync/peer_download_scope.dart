import 'package:flutter/widgets.dart';

import '../../services/sync/peer_downloader.dart';

/// Dá às listas acesso ao download do par sem passar por cada seção.
class PeerDownloadScope extends InheritedWidget {
  const PeerDownloadScope({
    required this.downloader,
    required super.child,
    super.key,
  });

  final PeerDownloader downloader;

  static PeerDownloader? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<PeerDownloadScope>()
      ?.downloader;

  @override
  bool updateShouldNotify(PeerDownloadScope oldWidget) =>
      downloader != oldWidget.downloader;
}
