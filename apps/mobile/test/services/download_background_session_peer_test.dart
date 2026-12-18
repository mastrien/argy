import 'dart:async';

import 'package:argy/domain/argy_error.dart';
import 'package:argy/services/download_background_session.dart';
import 'package:argy/services/media_tools_port.dart';
import 'package:argy/services/sync/peer_downloader.dart';
import 'package:argy/services/sync/peer_uploader.dart';
import 'package:argy/services/sync/sync_connection.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/download_test_rig.dart';
import '../support/entry_test_data.dart';
import '../support/fake_download_keep_alive.dart';
import '../support/fake_peer_download.dart';

void main() {
  late DownloadTestRig downloads;
  late PeerDownloadRig peerRig;
  late PeerDownloader peerDownloader;
  late PeerUploader peerUploader;
  late FakeDownloadKeepAlive keepAlive;
  late DownloadBackgroundSession session;

  setUp(() async {
    downloads = await DownloadTestRig.create();
    downloads.tools.probedEntries = [
      const ProbedMediaEntry(
        url: 'https://www.youtube.com/watch?v=v1',
        title: 'Faixa 1',
        author: 'Canal',
        durationSeconds: 180,
      ),
    ];
    peerRig = PeerDownloadRig();
    await peerRig.pair();
    peerRig.media.items.addAll([
      entryItem('a', filePath: '/a.mp3'),
      entryItem('b', filePath: '/b.mp3'),
      entryItem('remota'),
    ]);
    peerRig.computerHas(['remota']);
    peerDownloader = peerRig.downloader;
    peerUploader = PeerUploader(
      connection: SyncConnection(
        client: peerRig.server,
        store: peerRig.pairings,
      ),
      media: peerRig.transfers,
      library: peerRig.media,
    );
    keepAlive = FakeDownloadKeepAlive();
    session = DownloadBackgroundSession(
      downloads.queue,
      keepAlive,
      peerDownloader: peerDownloader,
      peerUploader: peerUploader,
    )..start();
  });

  tearDown(() async {
    await session.dispose();
    await downloads.close();
  });

  test('consulta vazia ao computador não aciona o segundo plano', () async {
    peerRig.transfers.requestedByComputer = const [];

    expect(await peerUploader.serve(), 0);
    await pumpEventQueue();

    expect(keepAlive.calls, isEmpty);
  });

  test(
    'segura o segundo plano durante envios ao computador e libera ao fim',
    () async {
      peerRig.transfers
        ..requestedByComputer = ['a', 'b']
        ..uploadGate = Completer<void>();

      final sending = peerUploader.serve();
      await pumpEventQueue();

      expect(keepAlive.calls, ['hold: 2 faixas sendo enviadas ao computador']);
      session.refresh();
      await pumpEventQueue();
      expect(keepAlive.calls, [
        'hold: 2 faixas sendo enviadas ao computador',
        'hold: 2 faixas sendo enviadas ao computador',
      ]);

      peerRig.transfers.uploadGate!.complete();
      expect(await sending, 2);
      await pumpEventQueue();

      expect(keepAlive.calls.last, 'release');
      expect(peerUploader.pendingUploadCount, 0);
    },
  );

  test(
    'libera o segundo plano se o envio ao computador falhar na rede',
    () async {
      peerRig.transfers
        ..requestedByComputer = ['a', 'b']
        ..uploadFailures['a/audio'] = const ArgyNetworkError('caiu');

      await expectLater(peerUploader.serve(), throwsA(isA<ArgyNetworkError>()));
      await pumpEventQueue();

      expect(peerUploader.pendingUploadCount, 0);
      expect(keepAlive.calls, [
        'hold: 2 faixas sendo enviadas ao computador',
        'release',
      ]);
    },
  );

  test('segura o segundo plano durante download vindo do computador', () async {
    peerRig.transfers.gate = Completer<void>();

    final fetching = peerDownloader.download('remota');
    await pumpEventQueue();

    expect(keepAlive.calls, ['hold: 1 download em andamento']);

    peerRig.transfers.gate!.complete();
    await fetching;
    await pumpEventQueue();

    expect(keepAlive.calls, ['hold: 1 download em andamento', 'release']);
  });

  test(
    'não libera enquanto outra transferência ainda está em andamento',
    () async {
      downloads.tools.downloadGate = Completer<void>();
      peerRig.transfers
        ..requestedByComputer = ['a']
        ..uploadGate = Completer<void>();

      await downloads.queue.enqueue('https://youtu.be/abc');
      await pumpEventQueue();
      expect(keepAlive.calls.last, 'hold: 1 download em andamento');

      final sending = peerUploader.serve();
      await pumpEventQueue();
      expect(keepAlive.calls.last, 'hold: 2 transferências em andamento');

      downloads.tools.downloadGate!.complete();
      await downloads.queue.whenIdle();
      await pumpEventQueue();
      expect(keepAlive.calls.last, 'hold: 1 faixa sendo enviada ao computador');
      expect(keepAlive.calls.where((call) => call == 'release'), isEmpty);

      peerRig.transfers.uploadGate!.complete();
      await sending;
      await pumpEventQueue();
      expect(keepAlive.calls.last, 'release');
    },
  );
}
