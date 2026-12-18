import 'dart:async';
import 'dart:developer';

import '../domain/downloads/download_activity_notice.dart';
import 'download_keep_alive_port.dart';
import 'download_queue.dart';
import 'sync/peer_downloader.dart';
import 'sync/peer_uploader.dart';

/// Liga o segundo plano enquanto há downloads ou transferências com o par e
/// o desliga só quando tudo termina.
class DownloadBackgroundSession {
  DownloadBackgroundSession(
    this._queue,
    this._keepAlive, {
    this.peerDownloader,
    this.peerUploader,
  });

  final DownloadQueue _queue;
  final DownloadKeepAlivePort _keepAlive;
  final PeerDownloader? peerDownloader;
  final PeerUploader? peerUploader;
  final List<StreamSubscription<void>> _subscriptions = [];
  Future<void> _lastCall = Future<void>.value();
  BackgroundTransferNotice? _announcedNotice;

  void start() {
    if (_subscriptions.isEmpty) {
      _subscriptions.add(_queue.changes.listen((_) => _sync()));
      if (peerDownloader case final downloader?) {
        _subscriptions.add(downloader.changes.listen((_) => _sync()));
      }
      if (peerUploader case final uploader?) {
        _subscriptions.add(uploader.changes.listen((_) => _sync()));
      }
    }
    _sync();
  }

  /// Refaz o `hold` quando o app volta à tela: o Android pode ter recusado ou
  /// parado o serviço enquanto ele estava fora, e a sessão não é avisada.
  void refresh() {
    if (_announcedNotice case final notice?) _enqueue(notice);
  }

  Future<void> dispose() async {
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _subscriptions.clear();
    await _lastCall;
  }

  void _sync() {
    final notice = describeBackgroundTransferActivity(
      downloadsCount:
          _queue.pendingWorkCount + (peerDownloader?.activeDownloadCount ?? 0),
      uploadsCount: peerUploader?.pendingUploadCount ?? 0,
    );
    if (notice == _announcedNotice) return;
    _announcedNotice = notice;
    _enqueue(notice);
  }

  // Em série: um `release` não pode ultrapassar o `hold` anterior.
  void _enqueue(BackgroundTransferNotice? notice) {
    _lastCall = _lastCall.then((_) => _announce(notice));
  }

  // Sem o segundo plano a transferência ainda funciona com o app aberto.
  // Nenhuma falha pode escapar: ela travaria a cadeia e o `release` nunca sairia.
  Future<void> _announce(BackgroundTransferNotice? notice) async {
    try {
      if (notice == null) return await _keepAlive.release();
      await _keepAlive.hold(title: notice.title, text: notice.text);
    } on Object catch (error) {
      log('Segundo plano indisponível: $error', name: 'argy.background');
    }
  }
}
