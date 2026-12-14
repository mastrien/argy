import 'dart:async';

import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/sync/peer_transfer.dart';
import 'package:argy/services/sync/sync_media_ports.dart';
import 'package:flutter_test/flutter_test.dart';

import '../domain/sync/sync_test_support.dart';
import '../support/entry_test_data.dart';
import '../support/fake_peer_download.dart';

void main() {
  late PeerDownloadRig rig;

  setUp(() async {
    rig = PeerDownloadRig();
    await rig.pair();
    rig.media.items.add(entryItem('a'));
    rig.computerHas(['a']);
  });

  test('preenche a entrada com o arquivo do computador', () async {
    final received = <double>[];

    await rig.downloader.download(
      'a',
      onProgress: (bytes, total) => received.add(bytes / total),
    );

    final item = rig.media.items.single;
    expect(item.hasLocalAudio, isTrue);
    expect(item.title, 'Faixa a');
    expect(item.audioHash, 'h' * 64);
    expect(rig.files.files.keys, [item.filePath]);
    expect(rig.files.files[item.filePath], [1, 2]);
    expect(received, [0.5, 1.0]);
  });

  test('avisa a faixa que passou a ter áudio, mas não a que falhou', () async {
    final completed = <String>[];
    rig.downloader.completed.listen(completed.add);
    rig.transfers.failures[SyncMediaKind.audio] = const ArgyNetworkError('x');
    await expectLater(
      rig.downloader.download('a'),
      throwsA(isA<ArgyNetworkError>()),
    );
    await pumpEventQueue();
    expect(completed, isEmpty);

    rig.transfers.failures.clear();
    await rig.downloader.download('a');
    // A que já toca aqui também avisa: quem pediu tinha uma lista antiga.
    await rig.downloader.download('a');
    await pumpEventQueue();

    expect(completed, ['a', 'a']);
  });

  test('traz a capa quando o computador tem', () async {
    rig.server.snapshot = library([track('a').copyWith(hasCover: true)]);
    // O armazenamento falso de capas lê do mesmo lugar que o de áudio.
    rig.workspace.files['/staging/peer-a/cover.png'] = [9];

    await rig.downloader.download('a');

    expect(rig.transfers.requested.map((request) => request.$2), [
      SyncMediaKind.audio,
      SyncMediaKind.cover,
    ]);
    expect(rig.workspace.covers.keys, ['/covers/a.png']);
  });

  test('capa que falha não impede a música', () async {
    rig.server.snapshot = library([track('a').copyWith(hasCover: true)]);
    rig.transfers.failures[SyncMediaKind.cover] = const ArgyNetworkError('x');

    await rig.downloader.download('a');

    expect(rig.media.items.single.hasLocalAudio, isTrue);
  });

  test('download interrompido não deixa arquivo nem preenche', () async {
    rig.transfers.failures[SyncMediaKind.audio] = const ArgyNetworkError('x');

    await expectLater(
      rig.downloader.download('a'),
      throwsA(isA<ArgyNetworkError>()),
    );

    expect(rig.files.files, isEmpty);
    expect(rig.media.items.single.hasLocalAudio, isFalse);
  });

  test(
    'entrada preenchida por outro caminho não ganha outro arquivo',
    () async {
      final gate = rig.transfers.gate = Completer<void>();
      final running = rig.downloader.download('a');
      await pumpEventQueue();
      rig.media.items[0] = entryItem('a', filePath: '/outro.mp3');
      gate.complete();

      await expectLater(running, throwsA(isA<ArgyInvalidInputError>()));

      expect(rig.files.files, isEmpty);
      expect(rig.media.items.single.filePath, '/outro.mp3');
    },
  );

  test('não baixa a mesma faixa duas vezes ao mesmo tempo', () async {
    final gate = rig.transfers.gate = Completer<void>();
    final running = rig.downloader.download('a');

    await expectLater(
      rig.downloader.download('a'),
      throwsA(isA<ArgyInvalidInputError>()),
    );
    gate.complete();
    await running;

    expect(rig.transfers.requested, hasLength(1));
  });

  test('sem áudio no computador não há o que baixar', () async {
    rig.computerHas(['a'], audio: false);

    await expectLater(
      rig.downloader.download('a'),
      throwsA(isA<ArgyNotFoundError>()),
    );
    expect(rig.transfers.requested, isEmpty);
  });

  test('faixa que já toca aqui é deixada como está', () async {
    rig.media.items[0] = entryItem('a', filePath: '/a.mp3');

    await rig.downloader.download('a');

    expect(rig.transfers.requested, isEmpty);
  });

  test(
    'o download fica no histórico, com o progresso enquanto chega',
    () async {
      final gate = rig.transfers.gate = Completer<void>();
      var changes = 0;
      rig.downloader.changes.listen((_) => changes++);
      final running = rig.downloader.download('a');
      await pumpEventQueue();

      expect(rig.history.transfers.single.status, PeerTransferStatus.running);
      expect(rig.history.transfers.single.title, 'Faixa a');
      expect(rig.downloader.activeProgress, {1: 0.5});

      gate.complete();
      await running;
      await pumpEventQueue();

      expect(rig.history.transfers.single.status, PeerTransferStatus.done);
      expect(rig.downloader.activeProgress, isEmpty);
      expect(changes, greaterThanOrEqualTo(3));
    },
  );

  test('a falha fica no histórico com o motivo', () async {
    rig.transfers.failures[SyncMediaKind.audio] = const ArgyNetworkError('x');

    await expectLater(rig.downloader.download('a'), throwsA(isA<ArgyError>()));

    final transfer = rig.history.transfers.single;
    expect(
      (transfer.status, transfer.message),
      (PeerTransferStatus.failed, 'x'),
    );
  });

  test('entrada que sumiu não é dada como baixada', () async {
    rig.media.items.clear();

    await expectLater(
      rig.downloader.download('a'),
      throwsA(isA<ArgyNotFoundError>()),
    );
  });

  test('identificador que viraria caminho não é baixado', () async {
    const unsafe = 'x/../..';
    rig.media.items.add(entryItem(unsafe));
    rig.server.snapshot = library([track(unsafe)]);

    await expectLater(
      rig.downloader.download(unsafe),
      throwsA(isA<ArgyNotFoundError>()),
    );

    expect(rig.transfers.requested, isEmpty);
    expect(rig.files.operations, isEmpty);
  });

  test('uma falha não apaga o arquivo que já tinha o mesmo nome', () async {
    await rig.downloader.download('a');
    final path = rig.media.items.single.filePath;
    rig.media.items[0] = entryItem('a');
    rig.transfers.failures[SyncMediaKind.audio] = const ArgyNetworkError('x');

    await expectLater(
      rig.downloader.download('a'),
      throwsA(isA<ArgyNetworkError>()),
    );

    expect(rig.files.files.keys, [path]);
  });

  test('compara o que falta em cada lado', () async {
    rig.media.items
      ..add(entryItem('b', filePath: '/b.mp3'))
      ..add(entryItem('nova', filePath: '/n.mp3'));
    rig.server.snapshot = library([
      track('a'),
      track('b', audio: false),
      track('outra'),
    ]);

    final difference = await rig.downloader.compare();

    expect(difference.onlyOnComputer.map((item) => item.id), ['a']);
    expect(difference.onlyHere.map((item) => item.id), ['b']);
    expect(difference.unsyncedCount, 2);
  });
}
