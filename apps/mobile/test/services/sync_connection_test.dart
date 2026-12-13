import 'dart:async';

import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/sync/sync_pairing.dart';
import 'package:argy/services/sync/sync_connection.dart';
import 'package:argy/services/sync/sync_ports.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_sync_ports.dart';

const String _virtual = 'http://172.20.0.1:7420';
const String _physical = 'http://192.168.0.10:7420';
const ArgySyncRejectedError _rejected = ArgySyncRejectedError('recusado');

void main() {
  late FakeSyncServerClient client;
  late InMemorySyncPairingStore store;
  late SyncConnection connection;

  setUp(() {
    client = FakeSyncServerClient();
    store = InMemorySyncPairingStore();
    connection = SyncConnection(client: client, store: store);
  });

  test('guarda o primeiro endereço que responder, na frente', () async {
    client.answers[_physical] = sampleServerInfo;

    final pairing = await connection.pair(sampleSyncQr);

    expect(client.requested, [_virtual, _physical]);
    expect('${pairing.urls.first}', _physical);
    expect(store.pairing?.serverId, 'pc-1');
  });

  test('sem resposta nada é gravado', () async {
    await expectLater(
      connection.pair(sampleSyncQr),
      throwsA(isA<ArgyNetworkError>()),
    );
    expect(store.pairing, isNull);
  });

  test('a recusa vale mais que o endereço mudo, em qualquer ordem', () async {
    for (final url in [_virtual, _physical]) {
      client.answers
        ..clear()
        ..[url] = _rejected;
      await expectLater(connection.pair(sampleSyncQr), throwsA(_rejected));
    }
    expect(store.pairing, isNull);
  });

  test('um QR recusado mantém o pareamento anterior', () async {
    client.answers[_physical] = sampleServerInfo;
    final first = await connection.pair(sampleSyncQr);
    client.answers.clear();

    await expectLater(
      connection.pair(sampleSyncQr),
      throwsA(isA<ArgyNetworkError>()),
    );

    expect(store.pairing, same(first));
  });

  test('não aceita outro computador nem outra versão', () async {
    client.answers[_physical] = sampleServerInfo;
    await connection.pair(sampleSyncQr);
    for (final info in const [
      SyncServerInfo(serverId: 'pc-2', name: 'Outro', protocolVersion: 1),
      SyncServerInfo(serverId: 'pc-1', name: 'PC', protocolVersion: 2),
    ]) {
      client.answers[_physical] = info;
      await expectLater(
        connection.reconnect(),
        throwsA(isA<ArgySyncRejectedError>()),
      );
    }
    expect(store.pairing?.serverId, 'pc-1');
  });

  test('uma reconexão lenta não desfaz o desparear nem o QR novo', () async {
    client.answers['http://192.168.0.10:7420'] = sampleServerInfo;
    await connection.pair(sampleSyncQr);
    final newer = SyncPairing(
      name: 'Outro',
      urls: [Uri.parse('http://192.168.0.11:7420')],
      token: 'f' * 64,
    );
    for (final change in [connection.unpair, () => store.save(newer)]) {
      await store.save(parseSyncPairing(sampleSyncQr));
      final gate = client.gate = Completer<void>();
      final reconnecting = connection.reconnect();
      final refused = expectLater(
        reconnecting,
        throwsA(isA<ArgyNotFoundError>()),
      );
      await pumpEventQueue();
      await change();
      gate.complete();
      await refused;
    }

    expect((await store.read())?.name, 'Outro');
  });

  test('desparear esquece o computador', () async {
    client.answers[_physical] = sampleServerInfo;
    await connection.pair(sampleSyncQr);

    await connection.unpair();

    expect(await connection.savedPairing(), isNull);
    await expectLater(
      connection.reconnect(),
      throwsA(isA<ArgyNotFoundError>()),
    );
  });
}
