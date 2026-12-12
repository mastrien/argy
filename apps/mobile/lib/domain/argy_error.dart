sealed class ArgyError implements Exception {
  const ArgyError(this.message);

  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

final class ArgyInvalidInputError extends ArgyError {
  const ArgyInvalidInputError(super.message);
}

final class ArgyPersistenceError extends ArgyError {
  const ArgyPersistenceError(super.message);
}

final class ArgyNotFoundError extends ArgyError {
  const ArgyNotFoundError(super.message);
}

final class ArgyToolExecutionError extends ArgyError {
  const ArgyToolExecutionError(
    super.message, {
    this.diagnostics = const [],
    this.toolOutput = '',
  });

  /// Linhas da ferramenta para o histórico; longas demais para o aviso.
  final List<String> diagnostics;

  /// Saída de erro crua, só para decidir o que fazer; nunca vai para a tela.
  final String toolOutput;
}

/// O computador respondeu, mas não aceita este pareamento.
final class ArgySyncRejectedError extends ArgyError {
  const ArgySyncRejectedError(super.message);
}

final class ArgyNetworkError extends ArgyError {
  const ArgyNetworkError(super.message);
}

final class ArgyPlaybackError extends ArgyError {
  const ArgyPlaybackError(super.message);
}

final class ArgyUpdateError extends ArgyError {
  const ArgyUpdateError(super.message);
}

final class ArgyBackgroundExecutionError extends ArgyError {
  const ArgyBackgroundExecutionError(super.message);
}
