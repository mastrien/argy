const String userCancellationReason = 'Cancelado pelo usuário.';

class DownloadCancelToken {
  String? _reason;

  bool get isCancelled => _reason != null;
  String get reason => _reason ?? userCancellationReason;

  void cancel([String reason = userCancellationReason]) {
    _reason ??= reason;
  }
}

final class DownloadCancelled implements Exception {
  const DownloadCancelled(this.reason);

  final String reason;
}
