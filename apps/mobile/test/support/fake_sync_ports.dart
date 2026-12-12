import 'dart:async';

import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/sync/sync_pairing.dart';
import 'package:argy/services/sync/sync_connection.dart';
import 'package:argy/services/sync/sync_ports.dart';

/// Os mesmos campos que o desktop põe no QR (sync_pairing.rs).
const String sampleSyncQr =
    '{"argy":1,"name":"PC da sala",'
    '"urls":["http://172.20.0.1:7420","http://192.168.0.10:7420"],'
    '"token":"0123456789abcdef0123456789abcdef'
    '0123456789abcdef0123456789abcdef"}';

const SyncServerInfo sampleServerInfo = SyncServerInfo(
  serverId: 'pc-1',
  name: 'PC da sala',
  protocolVersion: 1,
);

/// Responde por endereço; o que não está em [answers] não responde.
final class FakeSyncServerClient implements SyncServerClientPort {
  final Map<String, Object> answers = {};
  final List<String> requested = [];

  /// Enquanto não completar, nenhuma consulta responde.
  Completer<void>? gate;

  @override
  Future<SyncServerInfo> fetchInfo(Uri server, String token) async {
    requested.add('$server');
    await gate?.future;
    return switch (answers['$server']) {
      final SyncServerInfo info => info,
      final ArgyError error => throw error,
      _ => throw const ArgyNetworkError('sem resposta'),
    };
  }
}

final class InMemorySyncPairingStore implements SyncPairingStorePort {
  SyncPairing? pairing;

  @override
  Future<SyncPairing?> read() async => pairing;

  @override
  Future<void> save(SyncPairing value) async => pairing = value;

  @override
  Future<void> clear() async => pairing = null;
}

SyncConnection buildFakeSyncConnection() => SyncConnection(
  client: FakeSyncServerClient(),
  store: InMemorySyncPairingStore(),
);
