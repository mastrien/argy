import 'dart:async';

import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/downloads/download_job_stage.dart';
import 'package:argy/services/download_background_session.dart';
import 'package:argy/services/media_tools_port.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/download_test_rig.dart';
import '../support/fake_download_keep_alive.dart';
import '../support/wait_until.dart';

const String _videoUrl = 'https://youtu.be/abc';
const String _one = 'hold: 1 download em andamento';

ProbedMediaEntry _entry(int index) => ProbedMediaEntry(
  url: 'https://www.youtube.com/watch?v=v$index',
  title: 'Faixa $index',
  author: 'Canal',
  durationSeconds: 200,
);

void main() {
  late DownloadTestRig rig;
  late FakeDownloadKeepAlive keepAlive;
  late DownloadBackgroundSession session;

  setUp(() async {
    rig = await DownloadTestRig.create();
    rig.tools.probedEntries = [_entry(1)];
    keepAlive = FakeDownloadKeepAlive();
    session = DownloadBackgroundSession(rig.queue, keepAlive)..start();
  });
  tearDown(() async {
    await session.dispose();
    await rig.close();
  });

  Future<void> settle() async {
    await rig.queue.whenIdle();
    await pumpEventQueue();
  }

  test('sem trabalho, o segundo plano não é acionado', () async {
    await pumpEventQueue();

    expect(keepAlive.calls, isEmpty);
  });

  test('segura desde a consulta do link, antes de existir um job', () async {
    rig.tools.probeGate = Completer<void>();
    final enqueued = rig.queue.enqueue(_videoUrl);
    await pumpEventQueue();

    expect(keepAlive.calls, [_one]);
    expect(await rig.jobs.listJobs(), isEmpty);

    rig.tools.probeGate!.complete();
    await enqueued;
    await settle();
  });

  test('só libera depois de o job chegar ao estado final', () async {
    rig.tools.downloadGate = Completer<void>();
    await rig.queue.enqueue(_videoUrl);
    await waitUntil(() => rig.tools.downloadStarts.isNotEmpty);
    await pumpEventQueue();

    expect(keepAlive.calls, [_one]);

    rig.tools.downloadGate!.complete();
    await settle();

    expect(keepAlive.calls, [_one, 'release']);
    final jobs = await rig.jobs.listJobs();
    expect(jobs.single.stage, DownloadJobStage.completed);
  });

  test('o aviso acompanha a quantidade de downloads pendentes', () async {
    rig.tools.probedEntries = [_entry(1), _entry(2), _entry(3)];
    rig.tools.downloadGate = Completer<void>();
    final created = await rig.queue.enqueue(_videoUrl);
    await pumpEventQueue();
    expect(keepAlive.calls.last, 'hold: 3 downloads em andamento');

    await rig.queue.cancel(created.last.id);
    await pumpEventQueue();
    expect(keepAlive.calls.last, 'hold: 2 downloads em andamento');

    rig.tools.downloadGate!.complete();
    await settle();

    expect(keepAlive.calls.last, 'release');
    expect(keepAlive.calls.where((call) => call == 'release'), hasLength(1));
  });

  test('consulta que falha também libera', () async {
    rig.tools.probeError = const ArgyToolExecutionError('sem rede');

    await expectLater(
      rig.queue.enqueue(_videoUrl),
      throwsA(isA<ArgyToolExecutionError>()),
    );
    await settle();

    expect(keepAlive.calls.last, 'release');
  });

  test('um novo download depois de ocioso segura de novo', () async {
    await rig.queue.enqueue(_videoUrl);
    await settle();
    keepAlive.calls.clear();

    await rig.queue.enqueue(_videoUrl);
    await settle();

    expect(keepAlive.calls, [_one, 'release']);
  });

  test('a liberação não ultrapassa um hold ainda em andamento', () async {
    keepAlive.holdGate = Completer<void>();
    await rig.queue.enqueue(_videoUrl);
    await settle();
    expect(keepAlive.calls, isEmpty);

    keepAlive.holdGate!.complete();
    await pumpEventQueue();

    expect(keepAlive.calls, [_one, 'release']);
  });

  test('falha no segundo plano não interrompe o download', () async {
    keepAlive.holdError = const ArgyBackgroundExecutionError('recusado');

    await rig.queue.enqueue(_videoUrl);
    await settle();

    expect(keepAlive.calls, [_one, 'release']);
    final jobs = await rig.jobs.listJobs();
    expect(jobs.single.stage, DownloadJobStage.completed);
  });

  test('um erro fora do esperado não trava a cadeia', () async {
    keepAlive.holdError = StateError('inesperado');

    await rig.queue.enqueue(_videoUrl);
    await settle();

    expect(keepAlive.calls, [_one, 'release']);
  });

  test('voltar ao app refaz o hold só se houver trabalho', () async {
    session.refresh();
    await pumpEventQueue();
    expect(keepAlive.calls, isEmpty);

    rig.tools.downloadGate = Completer<void>();
    await rig.queue.enqueue(_videoUrl);
    await pumpEventQueue();
    session.refresh();
    await pumpEventQueue();
    expect(keepAlive.calls, [_one, _one]);

    rig.tools.downloadGate!.complete();
    await settle();
    session.refresh();
    await pumpEventQueue();
    expect(keepAlive.calls, [_one, _one, 'release']);
  });

  test('começar com trabalho já pendente segura na hora', () async {
    await session.dispose();
    rig.tools.probeGate = Completer<void>();
    final enqueued = rig.queue.enqueue(_videoUrl);

    final late = FakeDownloadKeepAlive();
    session = DownloadBackgroundSession(rig.queue, late)..start();
    await pumpEventQueue();

    expect(late.calls, [_one]);
    rig.tools.probeGate!.complete();
    await enqueued;
    await settle();
  });
}
