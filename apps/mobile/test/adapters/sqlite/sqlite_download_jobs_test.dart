import 'package:argy/adapters/sqlite/sqlite_download_jobs.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/downloads/download_job_stage.dart';
import 'package:argy/domain/downloads/download_job.dart';
import 'package:argy/domain/media/audio_output_format.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/download_test_rig.dart';

void main() {
  late DownloadTestRig rig;
  late SqliteDownloadJobs jobs;

  setUp(() async {
    rig = await DownloadTestRig.create();
    jobs = rig.jobs;
  });

  tearDown(() => rig.close());

  test(
    'estágio, progresso, temporário e conclusão são relidos do banco',
    () async {
      final job = await rig.insertQueuedJob(id: 'dl-1');

      await jobs.updateStage(
        'dl-1',
        DownloadJobStage.downloadingTempVideo,
        25,
        'baixando',
        5,
      );
      await jobs.updateProgress('dl-1', 40, 6);
      await jobs.recordTempVideo('dl-1', '/s/t.mp4', 999, 7);
      var saved = await jobs.getJob('dl-1');
      expect(saved.stage, DownloadJobStage.downloadingTempVideo);
      expect(saved.progressPercent, 40);
      expect(saved.tempVideoPath, '/s/t.mp4');
      expect(saved.tempVideoBytes, 999);
      expect(saved.tempVideoDeleted, isFalse);
      expect(saved.updatedAtEpochMs, 7);

      await jobs.recordTempVideoDeleted('dl-1', 8);
      await jobs.markCompleted('dl-1', 'Título', 'Autor', 'media-1', 9);
      saved = await jobs.getJob('dl-1');
      expect(saved.tempVideoDeleted, isTrue);
      expect(saved.stage, DownloadJobStage.completed);
      expect(saved.progressPercent, 100);
      expect(saved.title, 'Título');
      expect(saved.resultMediaId, 'media-1');
      expect(saved.sourceUrl, job.sourceUrl);
    },
  );

  test('reabrir volta à fila e limpa o motivo do cancelamento', () async {
    await rig.insertQueuedJob(id: 'a');
    await jobs.updateProgress('a', 80, 1);
    await jobs.recordTempVideo('a', '/s/t.mp4', 9, 2);
    await jobs.markCancelled('a', 'pelo usuário', 3);

    await jobs.reopenJob('a', 'de novo', 4);

    final reopened = await jobs.getJob('a');
    expect(reopened.stage, DownloadJobStage.queued);
    expect(reopened.progressPercent, 0);
    expect(reopened.statusMessage, 'de novo');
    expect(reopened.cancellationReason, isNull);
    expect(reopened.tempVideoPath, '/s/t.mp4');
    expect(reopened.updatedAtEpochMs, 4);
  });

  test('cancelamento grava o motivo e falha grava a mensagem', () async {
    await rig.insertQueuedJob(id: 'a');
    await rig.insertQueuedJob(id: 'b');

    await jobs.markCancelled('a', 'não é vídeo', 1);
    await jobs.markFailed('b', 'ffmpeg falhou', 2);

    final cancelled = await jobs.getJob('a');
    expect(cancelled.stage, DownloadJobStage.cancelled);
    expect(cancelled.cancellationReason, 'não é vídeo');
    final failed = await jobs.getJob('b');
    expect(failed.stage, DownloadJobStage.failed);
    expect(failed.statusMessage, 'ffmpeg falhou');
    expect(failed.cancellationReason, isNull);
  });

  test(
    'lista do mais novo para o mais antigo e eventos em ordem de gravação',
    () async {
      await rig.insertQueuedJob(id: 'velho');
      await rig.insertQueuedJob(id: 'novo');
      await jobs.appendEvent('velho', DownloadJobStage.queued, 'um', 1);
      await jobs.appendEvent(
        'velho',
        DownloadJobStage.validatingSource,
        'dois',
        1,
      );

      expect([for (final j in await jobs.listJobs()) j.id], ['novo', 'velho']);
      expect(
        [for (final e in await jobs.listEvents('velho')) e.message],
        ['um', 'dois'],
      );
      expect(await jobs.listEvents('novo'), isEmpty);
    },
  );

  test('job inexistente lança ArgyNotFoundError', () async {
    await expectLater(jobs.getJob('nada'), throwsA(isA<ArgyNotFoundError>()));
    await expectLater(
      jobs.markFailed('nada', 'x', 1),
      throwsA(isA<ArgyNotFoundError>()),
    );
  });

  test('estágio inválido no banco vira ArgyPersistenceError', () async {
    await rig.insertQueuedJob(id: 'x');
    await rig.database.update('download_jobs', {'stage': 'voando'});

    await expectLater(jobs.listJobs(), throwsA(isA<ArgyPersistenceError>()));
  });

  test('categoria manual do job é gravada e relida', () async {
    await jobs.insertJob(
      DownloadJob(
        id: 'm',
        sourceUrl: 'https://youtu.be/m',
        sourceProvider: MediaSourceProvider.youtube,
        title: 'T',
        author: 'A',
        audioFormat: AudioOutputFormat.opus,
        bitrateKbps: 160,
        manualCategory: MediaCategory.podcast,
        stage: DownloadJobStage.queued,
        progressPercent: 0,
        tempVideoDeleted: false,
        statusMessage: 'fila',
        createdAtEpochMs: 1,
        updatedAtEpochMs: 1,
      ),
    );

    final saved = await jobs.getJob('m');
    expect(saved.manualCategory, MediaCategory.podcast);
    expect(saved.audioFormat, AudioOutputFormat.opus);
    expect(saved.bitrateKbps, 160);
  });
}
