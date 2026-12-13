import '../../domain/sync/peer_transfer.dart';

/// O histórico dos downloads do par. Falhas são `ArgyPersistenceError`.
abstract interface class PeerTransferLogPort {
  Future<int> start(String trackId, String title, int atEpochMs);

  /// Sem [failure], o download terminou bem.
  Future<void> finish(int id, {String? failure});

  /// Os mais novos primeiro.
  Future<List<PeerTransfer>> recent({int limit = 50});

  /// Marca como falhos os que o app deixou pela metade ao ser encerrado.
  Future<void> recoverInterrupted();
}
