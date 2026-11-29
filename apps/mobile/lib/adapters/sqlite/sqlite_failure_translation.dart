import '../../domain/argy_error.dart';

/// Converte falhas de driver e de dado corrompido em erro de domínio tipado.
Future<T> guardSqliteOperation<T>(
  String action,
  Future<T> Function() operation,
) async {
  try {
    return await operation();
  } on ArgyError {
    rethrow;
  } on FormatException catch (error) {
    throw ArgyPersistenceError('$action: ${error.message}');
  } on Exception catch (error) {
    throw ArgyPersistenceError('$action: $error');
  }
}
