import 'dart:async';

import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/downloads/download_job_stage.dart';
import 'package:argy/domain/media/audio_output_format.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:argy/services/download_queue.dart';
import 'package:argy/services/media_tools_port.dart';
import 'package:argy/services/retained_downloads.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/download_test_rig.dart';
import '../support/wait_until.dart';

ProbedMediaEntry _entry(int index) => ProbedMediaEntry(
  url: 'https://www.youtube.com/watch?v=v$index',
  title: 'Faixa $index',
  author: 'Canal',
  durationSeconds: 200,
);

void main() {
  late DownloadTestRig rig;

  setUp(() async => rig = await DownloadTestRig.create());
  tearDown(() => rig.close());

  test('playlist vira um job por item, cada um com sua auditoria', () async {
    rig.tools.probedEntries = [_entry(1), _entry(2), _entry(3)];

    final created = await rig.queue.enqueue(
      'https://www.youtube.com/playlist?list=PL1',
      audioFormat: AudioOutputFormat.flac,
      manualCategory: MediaCategory.podcast,
    );
    await rig.queue.whenIdle();

    expect(created.map((job) => job.title), ['Faixa 1', 'Faixa 2', 'Faixa 3']);
    final saved = await rig.jobs.listJobs();
    expect(saved, hasLength(3));
    expect(
      saved.every((job) => job.stage == DownloadJobStage.completed),
      isTrue,
    );
    for (final job in saved) {
      final events = await rig.jobs.listEvents(job.id);
      expect(events.first.stage, DownloadJobStage.queued);
      expect(events.first.message, 'Tarefa adicionada à fila.');
      expect(events.last.stage, DownloadJobStage.completed);
    }
    final items = await rig.media.listMediaItems(const MediaLibraryFilter());
    expect(items, hasLength(3));
    expect(
      items.every((item) => item.category == MediaCategory.podcast),
      isTrue,
    );
    expect(items.every((item) => item.isCategoryManual), isTrue);
    expect(
      items.every((item) => item.audioFormat == AudioOutputFormat.flac),
      isTrue,
    );
  });

  test('usa formato e bitrate padrão das configurações', () async {
    rig.tools.probedEntries = [_entry(1)];

    final job = (await rig.queue.enqueue('https://youtu.be/v1')).single;
    await rig.queue.whenIdle();

    expect(job.audioFormat, AudioOutputFormat.mp3);
    expect(job.bitrateKbps, 320);
  });

  test('no máximo 2 jobs ativos; os demais esperam', () async {
    rig.tools.downloadGate = Completer<void>();
    rig.tools.probedEntries = [_entry(1), _entry(2), _entry(3), _entry(4)];

    await rig.queue.enqueue('https://www.youtube.com/playlist?list=PL1');
    await waitUntil(() => rig.tools.downloadStarts.length == 2);
    await pumpEventQueue();

    expect(maxConcurrentDownloadJobs, 2);
    expect(rig.queue.runningCount, 2);
    expect(rig.tools.peakConcurrentDownloads, 2);
    final stages = [for (final job in await rig.jobs.listJobs()) job.stage];
    expect(stages.where((s) => s == DownloadJobStage.queued), hasLength(2));

    rig.tools.downloadGate!.complete();
    await rig.queue.whenIdle();

    expect(rig.tools.peakConcurrentDownloads, 2);
    final finished = await rig.jobs.listJobs();
    expect(
      finished.every((j) => j.stage == DownloadJobStage.completed),
      isTrue,
    );
  });

  test('cancelar um job que ainda espera na fila', () async {
    rig.tools.downloadGate = Completer<void>();
    rig.tools.probedEntries = [_entry(1), _entry(2), _entry(3)];
    final created = await rig.queue.enqueue('https://youtu.be/playlist');
    await waitUntil(() => rig.tools.downloadStarts.length == 2);

    await rig.queue.cancel(created.last.id);
    rig.tools.downloadGate!.complete();
    await rig.queue.whenIdle();

    final cancelled = await rig.jobs.getJob(created.last.id);
    expect(cancelled.stage, DownloadJobStage.cancelled);
    expect(
      cancelled.cancellationReason,
      'Cancelado pelo usuário antes de iniciar.',
    );
    expect(rig.tools.downloadStarts, hasLength(2));
  });

  test('cancelar um job em andamento interrompe e limpa', () async {
    rig.tools.downloadGate = Completer<void>();
    rig.tools.probedEntries = [_entry(1)];
    final job = (await rig.queue.enqueue('https://youtu.be/v1')).single;
    await waitUntil(() => rig.tools.downloadStarts.length == 1);

    await rig.queue.cancel(job.id);
    rig.tools.downloadGate!.complete();
    await rig.queue.whenIdle();

    final saved = await rig.jobs.getJob(job.id);
    expect(saved.stage, DownloadJobStage.cancelled);
    expect(saved.tempVideoDeleted, isTrue);
    expect(await rig.workspace.stagingDirectoryExists(job.id), isFalse);
    expect(rig.tools.conversions, isEmpty);
    expect(await rig.media.listMediaItems(const MediaLibraryFilter()), isEmpty);
  });

  test('Google Drive entra como um único job, sem sondar o YouTube', () async {
    final created = await rig.queue.enqueue(
      'https://drive.google.com/file/d/ABC_1/view',
    );
    await rig.queue.whenIdle();

    expect(created.single.sourceProvider, MediaSourceProvider.googleDrive);
    expect(created.single.title, 'Google Drive (ABC_1)');
    expect(rig.tools.downloadStarts, isEmpty);
  });

  test('URL inválida ou de outra origem não cria job', () async {
    for (final url in ['não é url', 'https://vimeo.com/1']) {
      await expectLater(
        rig.queue.enqueue(url),
        throwsA(isA<ArgyInvalidInputError>()),
      );
    }
    expect(await rig.jobs.listJobs(), isEmpty);
  });

  test(
    'recuperação marca jobs interrompidos como falha e apaga o temporário',
    () async {
      final running = await rig.insertQueuedJob(id: 'dl-run');
      await rig.recorder.enterStage(
        running.id,
        DownloadJobStage.downloadingTempVideo,
        40,
        'Baixando',
      );
      await rig.recorder.tempVideoSaved(
        running.id,
        '/staging/dl-run/t.mp4',
        10,
        'salvo',
      );
      rig.workspace.simulateToolOutput('dl-run', 't.mp4', [1]);
      await rig.insertQueuedJob(id: 'dl-queued');
      await rig.insertQueuedJob(id: 'dl-done');
      await rig.recorder.completed('dl-done', 'T', 'A', 'media-9');

      await rig.queue.recoverInterruptedJobs();

      final interrupted = await rig.jobs.getJob('dl-run');
      expect(interrupted.stage, DownloadJobStage.failed);
      expect(interrupted.statusMessage, interruptedJobMessage);
      expect(interrupted.tempVideoDeleted, isTrue);
      expect(await rig.workspace.stagingDirectoryExists('dl-run'), isFalse);
      expect(
        (await rig.jobs.getJob('dl-queued')).stage,
        DownloadJobStage.failed,
      );
      expect(
        (await rig.jobs.getJob('dl-done')).stage,
        DownloadJobStage.completed,
      );
    },
  );

  test('o link aparece na consulta com aviso antes de ela terminar', () async {
    rig.tools.probedEntries = [_entry(1)];
    final gate = rig.tools.probeGate = Completer<void>();
    final seenOnNotify = <List<String>>[];
    final subscription = rig.queue.changes.listen(
      (_) => seenOnNotify.add(rig.queue.probingLinks),
    );

    final enqueued = rig.queue.enqueue(' https://youtu.be/v1 ');
    await waitUntil(() => rig.tools.probeStarts.isNotEmpty);
    await pumpEventQueue();

    expect(seenOnNotify, [
      ['https://youtu.be/v1'],
    ]);
    gate.complete();
    await enqueued;
    await rig.queue.whenIdle();
    await subscription.cancel();
    expect(rig.queue.probingLinks, isEmpty);
  });

  test('o fluxo de mudanças avisa a UI a cada transição', () async {
    rig.tools.probedEntries = [_entry(1)];
    var notifications = 0;
    final subscription = rig.queue.changes.listen((_) => notifications++);

    await rig.queue.enqueue('https://youtu.be/v1');
    await rig.queue.whenIdle();
    await pumpEventQueue();
    await subscription.cancel();

    expect(notifications, greaterThanOrEqualTo(2));
  });
}
