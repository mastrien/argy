import 'dart:async';

import 'package:argy/domain/downloads/download_job.dart';
import 'package:argy/domain/downloads/download_job_stage.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:argy/services/download_cancel_token.dart';
import 'package:argy/services/drive_http_port.dart';
import 'package:argy/services/media_tools_port.dart';
import 'package:argy/services/retained_downloads.dart';
import 'package:argy/services/retained_source_store.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/download_test_rig.dart';
import '../support/fake_drive_http.dart';
import '../support/fake_media_tools.dart';
import '../support/wait_until.dart';

const ProbedMediaEntry _entry = ProbedMediaEntry(
  url: 'https://youtu.be/abc',
  title: 'Faixa',
  author: 'Canal',
  durationSeconds: 200,
);

void main() {
  late DownloadTestRig rig;

  setUp(() async {
    rig = await DownloadTestRig.create();
    rig.tools.probedEntries = [_entry];
  });
  tearDown(() => rig.close());

  Future<List<MediaItem>> library() =>
      rig.media.listMediaItems(const MediaLibraryFilter());

  /// Roda um job até o fim e devolve o banco ao ponto em que o app morreu:
  /// áudio indexado, job ainda sem estado final.
  Future<DownloadJob> diedAfterIndexing({required bool folderDeleted}) async {
    final job = await rig.insertQueuedJob(id: 'dl-x');
    await rig.pipeline.run(job, DownloadCancelToken());
    await rig.database.update('download_jobs', {
      'stage': DownloadJobStage.cleaningTempVideo.storedValue,
      'temp_video_deleted': 0,
    });
    if (!folderDeleted) {
      rig.workspace.simulateToolOutput(job.id, 'temp.mp4', [1]);
      await rig.retainedSources.forget(job.id);
      await rig.workspace.writeTextFile(
        '/staging/dl-x/$retainedSourceManifestName',
        '{"videoPath":"/staging/dl-x/temp.mp4","title":"T","author":"A",'
            '"durationSeconds":9,"coverPath":null}',
      );
    }
    return job;
  }

  test('o id da mídia é gravado antes de ela entrar na biblioteca', () async {
    // O banco recusa a inclusão se nenhum job já apontar para a mídia.
    await rig.database.execute('''
CREATE TRIGGER require_pending_media BEFORE INSERT ON media_items
WHEN NOT EXISTS (SELECT 1 FROM download_jobs WHERE result_media_id = NEW.id)
BEGIN SELECT RAISE(ABORT, 'id pendente ausente'); END''');
    final job = await rig.insertQueuedJob();

    await rig.pipeline.run(job, DownloadCancelToken());

    final saved = await rig.jobs.getJob(job.id);
    expect(saved.stage, DownloadJobStage.completed);
    expect(saved.resultMediaId, (await library()).single.id);
  });

  for (final folderDeleted in [false, true]) {
    test('app morto após indexar (pasta apagada: $folderDeleted) conclui o job '
        'sem duplicar', () async {
      final job = await diedAfterIndexing(folderDeleted: folderDeleted);

      await rig.queue.recoverInterruptedJobs();
      await rig.queue.retry(job.id);
      await rig.queue.whenIdle();

      final saved = await rig.jobs.getJob(job.id);
      expect(saved.stage, DownloadJobStage.completed);
      expect(saved.tempVideoDeleted, isTrue);
      expect(await rig.workspace.stagingDirectoryExists(job.id), isFalse);
      expect(await library(), hasLength(1));
    });
  }

  test('repetir um job cuja mídia já foi indexada só o conclui', () async {
    final job = await diedAfterIndexing(folderDeleted: false);
    await rig.jobs.markFailed(job.id, 'falha ao concluir', 1);

    await rig.queue.retry(job.id);
    await rig.queue.whenIdle();

    expect((await rig.jobs.getJob(job.id)).stage, DownloadJobStage.completed);
    expect(await library(), hasLength(1));
    expect(rig.tools.conversions, hasLength(1));
  });

  test('sobra de um sucesso que não apagou some na abertura', () async {
    rig.workspace.failsOnDelete = true;
    final job = await rig.insertQueuedJob();
    await rig.pipeline.run(job, DownloadCancelToken());
    rig.workspace.failsOnDelete = false;

    await rig.queue.recoverInterruptedJobs();

    final saved = await rig.jobs.getJob(job.id);
    expect(saved.stage, DownloadJobStage.completed);
    expect(saved.tempVideoDeleted, isTrue);
    expect(await rig.workspace.stagingDirectoryExists(job.id), isFalse);
  });

  test('sobra de download parcial, sem botão, some na abertura', () async {
    rig.workspace.failsOnDelete = true;
    rig.tools.downloadError = toolFailure('caiu');
    final job = await rig.insertQueuedJob();
    await rig.pipeline.run(job, DownloadCancelToken());
    rig.workspace.failsOnDelete = false;

    await rig.queue.recoverInterruptedJobs();

    expect((await rig.jobs.getJob(job.id)).stage, DownloadJobStage.failed);
    expect(await rig.workspace.stagingDirectoryExists(job.id), isFalse);
  });

  test('a abertura não apaga um vídeo mantido', () async {
    rig.tools.convertError = toolFailure('ffmpeg');
    final job = await rig.insertQueuedJob();
    await rig.pipeline.run(job, DownloadCancelToken());

    await rig.queue.recoverInterruptedJobs();

    expect((await rig.jobs.getJob(job.id)).hasRetainedVideo, isTrue);
    expect(await rig.workspace.stagingDirectoryExists(job.id), isTrue);
  });

  for (final stage in [
    DownloadJobStage.failed,
    DownloadJobStage.convertingAudio,
  ]) {
    test(
      'job antigo ($stage) sem o arquivo deixa de oferecer o vídeo',
      () async {
        final job = await rig.insertQueuedJob(id: 'dl-old');
        await rig.recorder.tempVideoSaved(
          job.id,
          '/cache/gone.mp4',
          5,
          'salvo',
        );
        await rig.recorder.enterStage(job.id, stage, 70, 'antes');

        await rig.queue.recoverInterruptedJobs();

        final saved = await rig.jobs.getJob(job.id);
        expect(saved.stage, DownloadJobStage.failed);
        expect(saved.tempVideoDeleted, isTrue);
        expect(saved.hasRetainedVideo, isFalse);
      },
    );
  }

  test(
    'interrompido com download completo e sem marca mantém o vídeo',
    () async {
      final job = await rig.insertQueuedJob(id: 'dl-run');
      rig.workspace.simulateToolOutput(job.id, 'temp.mp4', [1]);
      await rig.recorder.tempVideoSaved(
        job.id,
        '/staging/dl-run/temp.mp4',
        1,
        'salvo',
      );

      await rig.queue.recoverInterruptedJobs();

      final saved = await rig.jobs.getJob(job.id);
      expect(saved.stage, DownloadJobStage.failed);
      expect(saved.statusMessage, contains(retainedVideoNote));
      expect(saved.hasRetainedVideo, isTrue);
    },
  );

  test('dados ilegíveis não apagam o vídeo que está no disco', () async {
    rig.tools.convertError = toolFailure('ffmpeg');
    final job = await rig.insertQueuedJob();
    await rig.pipeline.run(job, DownloadCancelToken());
    await rig.workspace.writeTextFile(
      '/staging/${job.id}/$retainedSourceManifestName',
      'corrompido',
    );

    await rig.queue.recoverInterruptedJobs();
    await rig.queue.retry(job.id);

    final saved = await rig.jobs.getJob(job.id);
    expect(saved.statusMessage, unreadableRetainedVideoMessage);
    expect(saved.hasRetainedVideo, isTrue);
    expect(rig.workspace.files, contains(saved.tempVideoPath));
  });

  test('mídia ausente, com outra na biblioteca, não conclui o job', () async {
    await rig.pipeline.run(
      await rig.insertQueuedJob(id: 'dl-other', url: 'https://youtu.be/other'),
      DownloadCancelToken(),
    );
    rig.tools.convertError = toolFailure('ffmpeg');
    final job = await rig.insertQueuedJob(id: 'dl-x');
    await rig.pipeline.run(job, DownloadCancelToken());
    await rig.jobs.recordResultMedia(job.id, 'media-apagada', 1);

    await rig.queue.recoverInterruptedJobs();

    final saved = await rig.jobs.getJob(job.id);
    expect(saved.stage, DownloadJobStage.failed);
    expect(saved.hasRetainedVideo, isTrue);
    expect(rig.workspace.files, contains(saved.tempVideoPath));
    expect(await library(), hasLength(1));
  });

  test('um vídeo vazio não conta como mantido', () async {
    rig.workspace.simulateToolOutput('dl-x', 'temp.mp4', []);
    await rig.workspace.writeTextFile(
      '/staging/dl-x/$retainedSourceManifestName',
      '{"videoPath":"/staging/dl-x/temp.mp4","title":"T","author":"A",'
          '"durationSeconds":9,"coverPath":null}',
    );

    expect(await rig.retainedSources.recall('dl-x'), isNull);
  });

  test('um job com problema não interrompe o acerto dos demais', () async {
    final broken = await rig.insertQueuedJob(id: 'dl-broken');
    await rig.recorder.tempVideoSaved(broken.id, '/gone.mp4', 1, 'salvo');
    final healthy = await rig.insertQueuedJob(id: 'dl-healthy');
    // O banco recusa gravar só o job com problema.
    await rig.database.execute('''
CREATE TRIGGER break_one BEFORE UPDATE ON download_jobs
WHEN NEW.id = 'dl-broken'
BEGIN SELECT RAISE(ABORT, 'registro com problema'); END''');

    await expectLater(rig.queue.recoverInterruptedJobs(), completes);

    expect((await rig.jobs.getJob(healthy.id)).stage, DownloadJobStage.failed);
  });

  test(
    'cancelar sem tamanho conhecido não mantém um parcial do Drive',
    () async {
      final token = DownloadCancelToken();
      Stream<List<int>> body() async* {
        yield mp4Header;
        token.cancel();
      }

      final drive = await DownloadTestRig.create(
        driveResponses: [
          DriveHttpResponse(
            statusCode: 200,
            contentType: 'video/mp4',
            body: body(),
          ),
        ],
      );
      addTearDown(drive.close);
      final job = await drive.insertQueuedJob(
        provider: MediaSourceProvider.googleDrive,
        url: 'https://drive.google.com/file/d/FILE1/view',
      );

      await drive.pipeline.run(job, token);

      final saved = await drive.jobs.getJob(job.id);
      expect(saved.stage, DownloadJobStage.cancelled);
      expect(saved.hasRetainedVideo, isFalse);
      expect(await drive.workspace.stagingDirectoryExists(job.id), isFalse);
    },
  );

  test('cancelar após o último trecho do Drive mantém o vídeo', () async {
    final token = DownloadCancelToken();
    Stream<List<int>> body() async* {
      yield mp4Header;
      token.cancel();
    }

    final drive = await DownloadTestRig.create(
      driveResponses: [
        DriveHttpResponse(
          statusCode: 200,
          contentType: 'video/mp4',
          contentLength: mp4Header.length,
          body: body(),
        ),
      ],
    );
    addTearDown(drive.close);
    final job = await drive.insertQueuedJob(
      provider: MediaSourceProvider.googleDrive,
      url: 'https://drive.google.com/file/d/FILE1/view',
    );

    await drive.pipeline.run(job, token);

    final saved = await drive.jobs.getJob(job.id);
    expect(saved.stage, DownloadJobStage.cancelled);
    expect(saved.hasRetainedVideo, isTrue);
    expect(drive.tools.inspectCalls, 0);
    expect(drive.tools.conversions, isEmpty);
  });

  group('corridas com a fila', () {
    Future<DownloadJob> retained() async {
      rig.tools.convertError = toolFailure('ffmpeg');
      final created = await rig.queue.enqueue('https://youtu.be/abc');
      await rig.queue.whenIdle();
      rig.tools.convertError = null;
      return rig.jobs.getJob(created.single.id);
    }

    test('apagar um job que voltou a rodar não faz nada', () async {
      final job = await retained();
      final gate = Completer<void>();
      rig.tools.convertGate = gate;
      await rig.queue.retry(job.id);
      await waitUntil(() => rig.tools.conversions.length == 2);

      await rig.queue.discardRetainedVideo(job.id);

      expect(await rig.workspace.stagingDirectoryExists(job.id), isTrue);
      gate.complete();
      await rig.queue.whenIdle();
      expect((await rig.jobs.getJob(job.id)).stage, DownloadJobStage.completed);
    });

    test(
      'cancelar um job reaberto que espera na fila mantém o vídeo',
      () async {
        final job = await retained();
        rig.tools.downloadGate = Completer<void>();
        rig.tools.probedEntries = [_entry, _entry];
        await rig.queue.enqueue('https://youtu.be/playlist');
        await rig.queue.retry(job.id);
        expect(rig.queue.runningCount, 2);

        await rig.queue.cancel(job.id);

        final saved = await rig.jobs.getJob(job.id);
        expect(saved.stage, DownloadJobStage.cancelled);
        expect(saved.hasRetainedVideo, isTrue);
        rig.tools.downloadGate!.complete();
        await rig.queue.whenIdle();
        expect(rig.tools.conversions, hasLength(3));
      },
    );
  });
}
