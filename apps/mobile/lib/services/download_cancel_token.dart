const String userCancellationReason = 'Cancelado pelo usuário.';

class DownloadCancelToken {
  String? _reason;
  final List<void Function()> _listeners = [];

  bool get isCancelled => _reason != null;
  String get reason => _reason ?? userCancellationReason;

  void cancel([String reason = userCancellationReason]) {
    if (_reason != null) return;
    _reason = reason;
    for (final listener in List.of(_listeners)) {
      listener();
    }
  }

  /// Chama `listener` já no cancelamento (ex.: matar o processo nativo);
  /// se o token já estava cancelado, chama na hora. Devolve o remover.
  void Function() onCancel(void Function() listener) {
    if (isCancelled) {
      listener();
      return () {};
    }
    _listeners.add(listener);
    return () => _listeners.remove(listener);
  }
}

final class DownloadCancelled implements Exception {
  const DownloadCancelled(this.reason);

  final String reason;
}
