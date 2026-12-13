enum SyncMediaKind { audio, cover }

typedef TransferProgress = void Function(int receivedBytes, int totalBytes);

abstract interface class SyncMediaClientPort {
  /// Grava em [targetPath] o arquivo da faixa e devolve o tipo informado. Só
  /// volta se chegou inteiro; senão lança [ArgyNetworkError] ou
  /// [ArgyPersistenceError] e o que chegou fica para quem chamou apagar.
  Future<String> download(
    Uri server,
    String token, {
    required String trackId,
    required SyncMediaKind kind,
    required String targetPath,
    TransferProgress? onProgress,
  });
}
