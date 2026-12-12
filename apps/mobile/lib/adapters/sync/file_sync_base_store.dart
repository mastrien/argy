import 'dart:convert';
import 'dart:io';

import '../../domain/argy_error.dart';
import '../../domain/sync/sync_library.dart';
import '../../domain/sync/sync_wire.dart';
import '../../services/sync/sync_library_ports.dart';

/// Um arquivo por computador, na mesma pasta do pareamento.
final class FileSyncBaseStore implements SyncBaseStorePort {
  const FileSyncBaseStore(this.directoryPath);

  final String directoryPath;

  // O identificador vem da rede: não pode virar um caminho.
  File _file(String serverId) {
    if (!RegExp(r'^[A-Za-z0-9-]{1,64}$').hasMatch(serverId)) {
      throw const ArgyInvalidInputError(
        'Identificação do computador inválida.',
      );
    }
    return File('$directoryPath/base-$serverId.json');
  }

  @override
  Future<SyncLibrary?> read(String serverId) async {
    final file = _file(serverId);
    try {
      if (!await file.exists()) return null;
      return parseSyncLibrary(jsonDecode(await file.readAsString()));
    } on FormatException {
      // Base estragada vale como primeira vez: junta tudo, sem excluir nada.
      return null;
    } on FileSystemException catch (error) {
      throw ArgyPersistenceError(
        'Falha ao ler a última sincronização: ${error.message}',
      );
    }
  }

  @override
  Future<void> save(String serverId, SyncLibrary library) async {
    final file = _file(serverId);
    try {
      await Directory(directoryPath).create(recursive: true);
      final temporary = File('${file.path}.tmp');
      await temporary.writeAsString(
        jsonEncode(encodeSyncLibrary(library)),
        flush: true,
      );
      await temporary.rename(file.path);
    } on FileSystemException catch (error) {
      throw ArgyPersistenceError(
        'Falha ao guardar a sincronização: ${error.message}',
      );
    }
  }
}
