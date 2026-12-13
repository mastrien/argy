import 'dart:async';

import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/stats/listening_record.dart';
import 'package:argy/domain/sync/sync_library.dart';
import 'package:argy/domain/sync/sync_side_changes.dart';
import 'package:argy/services/sync/sync_library_ports.dart';
import 'package:argy/services/sync/sync_runner.dart';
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

  /// A biblioteca que o computador entrega.
  SyncLibrary snapshot = const SyncLibrary();
  final List<Map<String, Object?>> applied = [];
  List<String> unknownIds = const [];
  ArgyError? applyFailure;

  @override
  Future<SyncLibrary> fetchSnapshot(Uri server, String token) async => snapshot;

  @override
  Future<List<String>> apply(
    Uri server,
    String token,
    Map<String, Object?> changes,
  ) async {
    if (applyFailure case final failure?) throw failure;
    applied.add(changes);
    return unknownIds;
  }

  final List<Map<String, Object?>> sentListening = [];
  List<ListeningRecord> computerListening = const [];
  ArgyError? listeningFailure;

  @override
  Future<List<ListeningRecord>> exchangeListening(
    Uri server,
    String token,
    Map<String, Object?> listening,
  ) async {
    if (listeningFailure case final failure?) throw failure;
    sentListening.add(listening);
    return computerListening;
  }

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

final class InMemorySyncLibrary implements SyncLibraryPort {
  SyncLibrary library = const SyncLibrary();
  final List<(Map<String, String>, SyncSideChanges)> applied = [];
  ArgyError? failure;

  @override
  Future<SyncLibrary> read() async => library;

  @override
  Future<void> apply(
    Map<String, String> renames,
    SyncSideChanges changes,
  ) async {
    if (failure case final error?) throw error;
    applied.add((renames, changes));
  }
}

final class InMemorySyncBaseStore implements SyncBaseStorePort {
  final Map<String, SyncLibrary> bases = {};

  @override
  Future<SyncLibrary?> read(String serverId) async => bases[serverId];

  @override
  Future<void> save(String serverId, SyncLibrary library) async =>
      bases[serverId] = library;
}

final class InMemorySyncListening implements SyncListeningPort {
  List<ListeningRecord> own = const [];
  final Map<String, List<ListeningRecord>> peers = {};

  @override
  Future<String> deviceId() async => 'cel-1';

  void Function()? onRead;

  @override
  Future<List<ListeningRecord>> ownRecords() async {
    onRead?.call();
    return own;
  }

  @override
  Future<void> replacePeer(
    String peerId,
    List<ListeningRecord> records,
  ) async => peers[peerId] = records;
}

SyncRunner buildFakeSyncRunner({
  InMemorySyncListening? listening,
  FakeSyncServerClient? client,
  InMemorySyncPairingStore? pairings,
  InMemorySyncLibrary? library,
  InMemorySyncBaseStore? bases,
}) {
  final server = client ?? FakeSyncServerClient();
  return SyncRunner(
    connection: SyncConnection(
      client: server,
      store: pairings ?? InMemorySyncPairingStore(),
    ),
    client: server,
    library: library ?? InMemorySyncLibrary(),
    bases: bases ?? InMemorySyncBaseStore(),
    listening: listening ?? InMemorySyncListening(),
  );
}
