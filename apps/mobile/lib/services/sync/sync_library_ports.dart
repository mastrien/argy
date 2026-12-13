import '../../domain/stats/listening_record.dart';
import '../../domain/sync/sync_library.dart';
import '../../domain/sync/sync_side_changes.dart';

/// A biblioteca deste aparelho, vista pela sincronização.
abstract interface class SyncLibraryPort {
  Future<SyncLibrary> read();

  /// Troca os `id` de [renames] e aplica [changes], tudo ou nada. Nunca apaga
  /// um arquivo.
  Future<void> apply(Map<String, String> renames, SyncSideChanges changes);
}

/// O que os dois aparelhos tinham ao fim da última sincronização, por PC.
abstract interface class SyncBaseStorePort {
  Future<SyncLibrary?> read(String serverId);
  Future<void> save(String serverId, SyncLibrary library);
}

/// O tempo ouvido, separado por quem ouviu.
abstract interface class SyncListeningPort {
  /// Identifica este aparelho para o computador.
  Future<String> deviceId();

  /// Só o que se ouviu aqui.
  Future<List<ListeningRecord>> ownRecords();

  /// Troca tudo o que se guardava de [peerId] por [records].
  Future<void> replacePeer(String peerId, List<ListeningRecord> records);
}
