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
  const ArgyToolExecutionError(super.message);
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
