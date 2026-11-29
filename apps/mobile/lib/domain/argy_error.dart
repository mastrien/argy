sealed class ArgyError implements Exception {
  const ArgyError(this.message);

  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

final class ArgyInvalidInputError extends ArgyError {
  const ArgyInvalidInputError(super.message);
}
