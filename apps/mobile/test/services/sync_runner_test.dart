import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:argy/domain/stats/listening_record.dart';
import 'package:argy/services/sync/sync_runner.dart';
import 'package:flutter_test/flutter_test.dart';

import '../domain/sync/sync_test_support.dart';
import '../support/fake_sync_ports.dart';

ListeningRecord _heard(String mediaId) => ListeningRecord(
  day: '2026-12-01',
  mediaId: mediaId,
  title: 'T',
  author: 'A',
  provider: MediaSourceProvider.youtube,
  category: MediaCategory.music,
  listenedMs: 10,
);

void main() {
  late FakeSyncServerClient client;
  late InMemorySyncLibrary phone;
  late InMemorySyncBaseStore bases;
  late InMemorySyncPairingStore pairings;
  late SyncRunner runner;
  late InMemorySyncListening listening;

  setUp(() async {
    client = FakeSyncServerClient()
      ..answers['http://192.168.0.10:7420'] = sampleServerInfo;
    phone = InMemorySyncLibrary()..library = library([track('cel')]);
    client.snapshot = library([track('pc')]);
    bases = InMemorySyncBaseStore();
    pairings = InMemorySyncPairingStore();
    listening = InMemorySyncListening()..own = [_heard('cel')];
    runner = buildFakeSyncRunner(
      client: client,
      pairings: pairings,
      library: phone,
      bases: bases,
      listening: listening,
    );
    await runner.connection.pair(sampleSyncQr);
  });

  test('envia ao PC, aplica aqui e guarda a base daquele PC', () async {
    final summary = await runner.run();

    expect((summary.newOnPhone, summary.newOnComputer), (1, 1));
    expect(summary.isComplete, isTrue);
    final sent = client.applied.single['newTracks']! as List;
    expect((sent.single as Map)['id'], 'cel');
    expect(phone.applied.single.$2.newTracks.single.id, 'pc');
    expect(bases.bases['pc-1']?.tracks.map((item) => item.id), ['pc', 'cel']);
  });

  test('se o PC recusar, nada muda aqui nem na base', () async {
    client.applyFailure = const ArgyNetworkError('caiu');

    await expectLater(runner.run(), throwsA(isA<ArgyNetworkError>()));

    expect(phone.applied, isEmpty);
    expect(bases.bases, isEmpty);
  });

  test('se aplicar aqui falhar, a base não avança', () async {
    phone.failure = const ArgyPersistenceError('cheio');

    await expectLater(runner.run(), throwsA(isA<ArgyPersistenceError>()));

    expect(bases.bases, isEmpty);
  });

  test('faixa que o PC não reconheceu segura a base', () async {
    client.unknownIds = ['cel'];

    final summary = await runner.run();

    expect(summary.isComplete, isFalse);
    expect(phone.applied, hasLength(1));
    expect(bases.bases, isEmpty);
  });

  test('sem nada para o PC, não envia', () async {
    client.snapshot = library([track('cel', audio: false)]);

    await runner.run();

    expect(client.applied, isEmpty);
  });

  test('grava o que toca antes de ler e avisa depois de aplicar', () async {
    final order = <String>[];
    final runner = SyncRunner(
      connection: buildFakeSyncRunner(
        client: client,
        pairings: pairings,
      ).connection,
      client: client,
      library: phone,
      bases: bases,
      listening: InMemorySyncListening(),
      beforeRead: () async => order.add('grava ${phone.applied.length}'),
      afterApply: (renames) async => order.add('avisa ${phone.applied.length}'),
    );

    await runner.run();

    expect(order, ['grava 0', 'avisa 1']);
  });

  test('troca o tempo ouvido e guarda o do PC à parte', () async {
    client.computerListening = [_heard('pc')];

    final summary = await runner.run();

    final sent = client.sentListening.single;
    expect(sent['deviceId'], 'cel-1');
    expect(((sent['records']! as List).single as Map)['mediaId'], 'cel');
    expect(listening.peers['pc-1']?.single.mediaId, 'pc');
    expect(summary.hasSyncedListening, isTrue);
  });

  test('só troca o tempo ouvido depois de aplicar os id novos', () async {
    var appliedBeforeExchange = -1;
    listening.onRead = () => appliedBeforeExchange = phone.applied.length;

    await runner.run();

    expect(appliedBeforeExchange, 1);
  });

  test('falha só no tempo ouvido não desfaz a biblioteca', () async {
    client.listeningFailure = const ArgyNetworkError('caiu');

    final summary = await runner.run();

    expect(summary.hasSyncedListening, isFalse);
    expect(summary.isComplete, isTrue);
    expect(phone.applied, hasLength(1));
    expect(bases.bases, contains('pc-1'));
    expect(listening.peers, isEmpty);
  });

  test('sem pareamento não há o que sincronizar', () async {
    await runner.connection.unpair();

    await expectLater(runner.run(), throwsA(isA<ArgyNotFoundError>()));
  });
}
