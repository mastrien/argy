import 'dart:async';

import '../domain/argy_error.dart';
import 'download_cancel_token.dart';

const List<Duration> interruptedDownloadDelays = [
  Duration(seconds: 2),
  Duration(seconds: 4),
  Duration(seconds: 8),
  Duration(seconds: 16),
  Duration(seconds: 30),
];
const int maxDownloadAttempts = 30;

/// Avanço que zera a contagem de falhas seguidas.
const int minRetryProgressBytes = 1024 * 1024;

typedef RetryWait = Future<void> Function(Duration delay);

/// Repete `attempt` enquanto a falha for de rede. Desiste depois de falhas
/// seguidas sem avanço, ou de [maxDownloadAttempts] no total, para uma rede que
/// cai a cada megabyte não prender o job para sempre.
Future<T> retryInterruptedDownload<T>({
  required Future<T> Function() attempt,
  required Future<int> Function() bytesOnDisk,
  required Future<void> Function(int nextAttempt, int bytes) onRetry,
  required DownloadCancelToken cancelToken,
  required RetryWait wait,
}) async {
  var failuresWithoutProgress = 0;
  var bytesAtLastReset = 0;
  for (var attemptNumber = 1; ; attemptNumber++) {
    try {
      return await attempt();
    } on ArgyNetworkError {
      _throwIfCancelled(cancelToken);
      final bytes = await bytesOnDisk();
      if (bytes - bytesAtLastReset >= minRetryProgressBytes) {
        failuresWithoutProgress = 0;
        bytesAtLastReset = bytes;
      }
      if (failuresWithoutProgress >= interruptedDownloadDelays.length ||
          attemptNumber >= maxDownloadAttempts) {
        rethrow;
      }
      await onRetry(attemptNumber + 1, bytes);
      await _waitUnlessCancelled(
        wait(interruptedDownloadDelays[failuresWithoutProgress++]),
        cancelToken,
      );
    } on Object {
      // O cliente fechado pelo cancelamento falha de formas variadas.
      _throwIfCancelled(cancelToken);
      rethrow;
    }
  }
}

Future<void> _waitUnlessCancelled(
  Future<void> delay,
  DownloadCancelToken cancelToken,
) async {
  final cancelled = Completer<void>();
  final stopListening = cancelToken.onCancel(() {
    if (!cancelled.isCompleted) cancelled.complete();
  });
  await Future.any([delay, cancelled.future]);
  stopListening();
  _throwIfCancelled(cancelToken);
}

void _throwIfCancelled(DownloadCancelToken token) {
  if (token.isCancelled) throw DownloadCancelled(token.reason);
}
