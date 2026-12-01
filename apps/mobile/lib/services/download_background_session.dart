import 'dart:async';
import 'dart:developer';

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

  /// Refaz o `hold` quando o app volta à tela: o Android pode ter recusado ou
  /// parado o serviço enquanto ele estava fora, e a sessão não é avisada.
  void refresh() {
    if (_announcedCount > 0) _enqueue(_announcedCount);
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
    _enqueue(count);
  }

  // Em série: um `release` não pode ultrapassar o `hold` anterior.
  void _enqueue(int count) {
    _lastCall = _lastCall.then((_) => _announce(count));
  }

  // Sem o segundo plano o download ainda funciona com o app aberto. Nenhuma
  // falha pode escapar: ela travaria a cadeia e o `release` nunca sairia.
  Future<void> _announce(int count) async {
    try {
      if (count == 0) return await _keepAlive.release();
      await _keepAlive.hold(
        title: downloadActivityNoticeTitle,
        text: describeDownloadActivity(count),
      );
    } on Object catch (error) {
      log('Segundo plano indisponível: $error', name: 'argy.background');
    }
  }
}
