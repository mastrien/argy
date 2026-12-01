import 'dart:async';
import 'dart:developer';

import '../domain/argy_error.dart';
import '../domain/downloads/download_activity_notice.dart';
import 'download_keep_alive_port.dart';
import 'download_queue.dart';

/// Liga o segundo plano enquanto a fila tem trabalho e o desliga ao esvaziar.
class DownloadBackgroundSession {
  DownloadBackgroundSession(this._queue, this._keepAlive);

  final DownloadQueue _queue;
  final DownloadKeepAlivePort _keepAlive;
  StreamSubscription<void>? _subscription;
  Future<void> _lastCall = Future<void>.value();
  int _announcedCount = 0;

  void start() {
    _subscription ??= _queue.changes.listen((_) => _sync());
    _sync();
  }

  Future<void> dispose() async {
    await _subscription?.cancel();
    _subscription = null;
    await _lastCall;
  }

  void _sync() {
    final count = _queue.pendingWorkCount;
    if (count == _announcedCount) return;
    _announcedCount = count;
    // Em série: um `release` não pode ultrapassar o `hold` anterior.
    _lastCall = _lastCall.then((_) => _announce(count));
  }

  // Sem o segundo plano o download ainda funciona com o app aberto, então a
  // falha não interrompe a fila.
  Future<void> _announce(int count) async {
    try {
      if (count == 0) return await _keepAlive.release();
      await _keepAlive.hold(
        title: downloadActivityNoticeTitle,
        text: describeDownloadActivity(count),
      );
    } on ArgyError catch (error) {
      log('Segundo plano indisponível: $error', name: 'argy.background');
    }
  }
}
