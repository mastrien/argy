import 'dart:convert';
import 'dart:io';

import '../../domain/argy_error.dart';
import '../../domain/sync/sync_pairing.dart';
import '../../services/sync/sync_ports.dart';

/// Guarda o pareamento numa pasta que o backup do Android ignora: o token dá
/// acesso à biblioteca do computador.
final class FileSyncPairingStore implements SyncPairingStorePort {
  const FileSyncPairingStore(this.directoryPath);

  final String directoryPath;

  File get _file => File('$directoryPath/pairing.json');

  @override
  Future<SyncPairing?> read() async {
    try {
      if (!await _file.exists()) return null;
      return parseSyncPairing(await _file.readAsString());
    } on ArgyInvalidInputError {
      // Arquivo estragado vale como sem pareamento.
      return null;
    } on FileSystemException catch (error) {
      throw ArgyPersistenceError('Falha ao ler o pareamento: ${error.message}');
    }
  }

  @override
  Future<void> save(SyncPairing pairing) async {
    try {
      await Directory(directoryPath).create(recursive: true);
      await _file.writeAsString(jsonEncode(pairing.toJson()), flush: true);
    } on FileSystemException catch (error) {
      throw ArgyPersistenceError(
        'Falha ao guardar o pareamento: ${error.message}',
      );
    }
  }

  @override
  Future<void> clear() async {
    try {
      if (await _file.exists()) await _file.delete();
    } on FileSystemException catch (error) {
      throw ArgyPersistenceError(
        'Falha ao apagar o pareamento: ${error.message}',
      );
    }
  }
}
