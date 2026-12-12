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
}

abstract interface class SyncPairingStorePort {
  Future<SyncPairing?> read();
  Future<void> save(SyncPairing pairing);
  Future<void> clear();
}
