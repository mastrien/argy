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
