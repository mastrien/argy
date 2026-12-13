enum PeerTransferStatus { running, done, failed }

/// Um download vindo do computador, como fica no histórico.
final class PeerTransfer {
  const PeerTransfer({
    required this.id,
    required this.title,
    required this.startedAtEpochMs,
    required this.status,
    this.message,
  });

  final int id;
  final String title;
  final int startedAtEpochMs;
  final PeerTransferStatus status;

  /// O motivo da falha.
  final String? message;
}
