import 'dart:async';

import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:argy/services/sync/peer_uploader.dart';
import 'package:argy/services/sync/sync_connection.dart';
import 'package:argy/services/sync/sync_media_ports.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/entry_test_data.dart';
import '../support/fake_peer_download.dart';

void main() {
  late PeerDownloadRig rig;
  late PeerUploader uploader;

  setUp(() async {
    rig = PeerDownloadRig();
    await rig.pair();
    rig.media.items.addAll([
      entryItem('a', filePath: '/a.mp3'),
      entryItem('b', filePath: '/b.mp3'),
      entryItem('falta'),
    ]);
    uploader = PeerUploader(
      connection: SyncConnection(client: rig.server, store: rig.pairings),
      media: rig.transfers,
      library: rig.media,
    );
  });

  MediaItem withCover(String id) => MediaItem(
    id: id,
    title: id,
    author: '',
    sourceUrl: '',
    sourceProvider: entryItem(id).sourceProvider,
    durationSeconds: 1,
    category: entryItem(id).category,
    isCategoryManual: false,
    audioFormat: entryItem(id).audioFormat,
    bitrateKbps: 320,
    filePath: '/$id.mp3',
    coverArtPath: '/capas/$id.PNG',
    lastPositionSeconds: 0,
    createdAtEpochMs: 1,
  );

  test('conta o que falta e envia só o que foi pedido e existe aqui', () async {
    rig.transfers.requestedByComputer = ['b', 'falta', 'sumiu'];

    expect(await uploader.serve(), 1);

    expect(rig.transfers.reportedMissing.single, ['falta']);
    expect(rig.transfers.uploads, [
      ('b', SyncMediaKind.audio, '/b.mp3', 'audio/mpeg'),
    ]);
  });

  test('a capa vai antes e a falha dela não impede o áudio', () async {
    rig.media.items[0] = withCover('a');
    rig.media.items[1] = withCover('b');
    rig.transfers
      ..requestedByComputer = ['a', 'b']
      ..uploadFailures['b/cover'] = const ArgyNetworkError('x');

    expect(await uploader.serve(), 2);

    expect(rig.transfers.uploads.map((sent) => (sent.$1, sent.$2, sent.$4)), [
      ('a', SyncMediaKind.cover, 'image/png'),
      ('a', SyncMediaKind.audio, 'audio/mpeg'),
      ('b', SyncMediaKind.audio, 'audio/mpeg'),
    ]);
  });

  test('problema de uma faixa não impede a próxima', () async {
    rig.transfers
      ..requestedByComputer = ['a', 'b']
      ..uploadFailures['a/audio'] = const ArgyPersistenceError('sumiu');

    expect(await uploader.serve(), 1);
    expect(rig.transfers.uploads.single.$1, 'b');
  });

  test('sem rede para tudo, e a próxima vez tenta de novo', () async {
    rig.transfers
      ..requestedByComputer = ['a', 'b']
      ..uploadFailures['a/audio'] = const ArgyNetworkError('caiu');

    await expectLater(uploader.serve(), throwsA(isA<ArgyNetworkError>()));
    expect(rig.transfers.uploads, isEmpty);

    rig.transfers.uploadFailures.clear();
    expect(await uploader.serve(), 2);
  });

  test('não atende duas vezes ao mesmo tempo', () async {
    final gate = rig.transfers.gate = Completer<void>();
    final running = uploader.serve();
    await pumpEventQueue();

    expect(await uploader.serve(), 0);
    gate.complete();
    await running;

    expect(rig.transfers.reportedMissing, hasLength(1));
  });

  test('sem pareamento não procura ninguém', () async {
    await rig.pairings.clear();
    rig.server.requested.clear();

    expect(await uploader.serve(), 0);
    expect(rig.server.requested, isEmpty);
  });
}
