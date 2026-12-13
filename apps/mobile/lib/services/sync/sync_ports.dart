import '../../domain/stats/listening_record.dart';
import '../../domain/sync/sync_library.dart';
import '../../domain/sync/sync_pairing.dart';

final class SyncServerInfo {
  const SyncServerInfo({
    required this.serverId,
    required this.name,
    required this.protocolVersion,
  });

  final String serverId;
  final String name;
  final int protocolVersion;
}

abstract interface class SyncServerClientPort {
  /// Lança [ArgySyncRejectedError] se o token não vale mais e
  /// [ArgyNetworkError] se o computador não responder.
  Future<SyncServerInfo> fetchInfo(Uri server, String token);

  Future<SyncLibrary> fetchSnapshot(Uri server, String token);

  /// Envia as mudanças; devolve os `id` que o computador não reconheceu.
  Future<List<String>> apply(
    Uri server,
    String token,
    Map<String, Object?> changes,
  );

  /// Entrega as escutas deste aparelho e devolve as do computador.
  Future<List<ListeningRecord>> exchangeListening(
    Uri server,
    String token,
    Map<String, Object?> listening,
  );
}

abstract interface class SyncPairingStorePort {
  Future<SyncPairing?> read();
  Future<void> save(SyncPairing pairing);
  Future<void> clear();
}
