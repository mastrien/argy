import 'package:argy/domain/downloads/download_job.dart';
import 'package:argy/domain/downloads/download_job_stage.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:argy/services/download_cancel_token.dart';
import 'package:argy/services/media_tools_port.dart';
import 'package:argy/services/retained_downloads.dart';
import 'package:argy/services/retained_source_store.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/download_test_rig.dart';
import '../support/fake_drive_http.dart';
import '../support/fake_media_tools.dart';

const String _youtubeUrl = 'https://youtu.be/abc';
const String _driveUrl = 'https://drive.google.com/file/d/FILE1/view';

const ProbedMediaEntry _entry = ProbedMediaEntry(
  url: _youtubeUrl,
  title: 'Faixa',
  author: 'Canal',
  durationSeconds: 200,
);

void main() {
  late DownloadTestRig rig;

  setUp(() async {
    rig = await DownloadTestRig.create(
      driveResponses: [
        driveResponse(
          contentType: 'video/mp4',
          disposition: 'attachment; filename="Aula 1.mp4"',
          chunks: [mp4Header],
        ),
      ],
    );
    rig.tools.probedEntries = [_entry];
  });
  tearDown(() => rig.close());

  Future<DownloadJob> download([String url = _youtubeUrl]) async {
    final created = await rig.queue.enqueue(url);
    await rig.queue.whenIdle();
    return rig.jobs.getJob(created.single.id);
  }

  Future<DownloadJob> failedConversion([String url = _youtubeUrl]) async {
    rig.tools.convertError = toolFailure('ffmpeg falhou');
    final job = await download(url);
    rig.tools.convertError = null;
    return job;
  }

  Future<DownloadJob> retry(String jobId) async {
    await rig.queue.retry(jobId);
    await rig.queue.whenIdle();
    return rig.jobs.getJob(jobId);
  }

  Future<List<String>> messagesOf(String jobId) async => [
    for (final event in await rig.jobs.listEvents(jobId)) event.message,
  ];

  Future<int> libraryCount() async =>
      (await rig.media.listMediaItems(const MediaLibraryFilter())).length;

  test('falha na conversão mantém o vídeo e avisa no histórico', () async {
    final job = await failedConversion();

    expect(job.stage, DownloadJobStage.failed);
    expect(job.statusMessage, 'ffmpeg falhou');
    expect(job.hasRetainedVideo, isTrue);
    expect(rig.workspace.files, contains(job.tempVideoPath));
    expect(await messagesOf(job.id), contains(startsWith(retainedVideoNote)));
  });

  test('tentar novamente só converte, conclui e apaga o vídeo', () async {
    final failed = await failedConversion();

    final done = await retry(failed.id);

    expect(done.stage, DownloadJobStage.completed);
    expect(done.tempVideoDeleted, isTrue);
    expect(done.hasRetainedVideo, isFalse);
    expect(rig.tools.downloadStarts, hasLength(1));
    expect(rig.tools.conversions, hasLength(2));
    final retried = rig.tools.conversions.last;
    expect(retried.inputVideoPath, failed.tempVideoPath);
    expect(retried.title, 'Título do vídeo');
    expect(retried.author, 'Canal');
    expect(retried.coverJpgPath, endsWith('/temp.jpg'));
    expect(await libraryCount(), 1);
    expect(await rig.workspace.stagingDirectoryExists(failed.id), isFalse);
  });

  test('uma nova falha mantém o vídeo para outra tentativa', () async {
    final failed = await failedConversion();
    rig.tools.convertError = toolFailure('falhou de novo');

    final again = await retry(failed.id);

    expect(again.statusMessage, 'falhou de novo');
    expect(again.hasRetainedVideo, isTrue);
  });

  test('repetir um job cancelado limpa o motivo do cancelamento', () async {
    final job = await rig.insertQueuedJob();
    final token = DownloadCancelToken();
    rig.tools.onConvertStart = token.cancel;
    await rig.pipeline.run(job, token);
    rig.tools.onConvertStart = null;

    final done = await retry(job.id);

    expect(done.stage, DownloadJobStage.completed);
    expect(done.cancellationReason, isNull);
  });

  test('Drive: falha do ffprobe mantém o vídeo e não baixa de novo', () async {
    rig.tools.inspectError = toolFailure('CANNOT LINK EXECUTABLE');
    final failed = await download(_driveUrl);
    expect(failed.hasRetainedVideo, isTrue);
    rig.tools.inspectError = null;

    final done = await retry(failed.id);

    expect(done.stage, DownloadJobStage.completed);
    expect(done.title, 'Aula 1');
    expect(rig.http.requested, hasLength(1));
    final item = (await rig.media.listMediaItems(
      const MediaLibraryFilter(),
    )).single;
    expect(item.durationSeconds, 300);
  });

  test('Drive: arquivo sem vídeo descoberto na repetição é apagado', () async {
    rig.tools.inspectError = toolFailure('ffprobe caiu');
    final failed = await download(_driveUrl);
    rig.tools
      ..inspectError = null
      ..inspection = const VideoInspection(
        hasVideoStream: false,
        durationSeconds: 1,
      );

    final rejected = await retry(failed.id);

    expect(rejected.stage, DownloadJobStage.cancelled);
    expect(rejected.tempVideoDeleted, isTrue);
    expect(await rig.workspace.stagingDirectoryExists(failed.id), isFalse);
  });

  test('apagar o vídeo remove a pasta, confirma e encerra a opção', () async {
    final failed = await failedConversion();

    await rig.queue.discardRetainedVideo(failed.id);
    final after = await retry(failed.id);

    expect(after.stage, DownloadJobStage.failed);
    expect(after.statusMessage, 'ffmpeg falhou');
    expect(after.tempVideoDeleted, isTrue);
    expect(await rig.workspace.stagingDirectoryExists(failed.id), isFalse);
    expect(rig.tools.conversions, hasLength(1));
  });

  test('falha ao apagar aparece no card e o vídeo continua listado', () async {
    final failed = await failedConversion();
    rig.workspace.failsOnDelete = true;

    await rig.queue.discardRetainedVideo(failed.id);

    final after = await rig.jobs.getJob(failed.id);
    expect(after.statusMessage, startsWith('Falha ao apagar'));
    expect(after.hasRetainedVideo, isTrue);
  });

  test('vídeo sumido do disco: explica no card e não baixa de novo', () async {
    final failed = await failedConversion();
    rig.workspace.files.remove(failed.tempVideoPath);

    final after = await retry(failed.id);

    expect(after.stage, DownloadJobStage.failed);
    expect(after.statusMessage, missingRetainedVideoMessage);
    expect(after.hasRetainedVideo, isFalse);
    expect(rig.tools.downloadStarts, hasLength(1));
    expect(rig.tools.conversions, hasLength(1));
  });

  test('toques repetidos não duplicam a tentativa', () async {
    final failed = await failedConversion();

    await Future.wait([
      rig.queue.retry(failed.id),
      rig.queue.retry(failed.id),
      rig.queue.discardRetainedVideo(failed.id),
    ]);
    await rig.queue.whenIdle();
    await rig.queue.retry(failed.id);
    await rig.queue.whenIdle();

    expect(rig.tools.conversions, hasLength(2));
    expect(await libraryCount(), 1);
  });

  test('job concluído não pode ser repetido', () async {
    final done = await download();

    await retry(done.id);

    expect(rig.tools.conversions, hasLength(1));
  });

  test('recuperação mantém o download completo interrompido', () async {
    final job = await rig.insertQueuedJob(id: 'dl-run');
    rig.workspace.simulateToolOutput(job.id, 'temp.mp4', [1, 2]);
    await rig.recorder.enterStage(
      job.id,
      DownloadJobStage.convertingAudio,
      70,
      'Convertendo',
    );
    await rig.recorder.tempVideoSaved(
      job.id,
      '/staging/dl-run/temp.mp4',
      2,
      'salvo',
    );
    await rig.workspace.writeTextFile(
      '/staging/dl-run/$retainedSourceManifestName',
      '{"videoPath":"/staging/dl-run/temp.mp4","title":"T","author":"A",'
          '"durationSeconds":9,"coverPath":null}',
    );

    await rig.queue.recoverInterruptedJobs();

    final recovered = await rig.jobs.getJob(job.id);
    expect(recovered.stage, DownloadJobStage.failed);
    expect(recovered.statusMessage, contains(retainedVideoNote));
    expect(recovered.hasRetainedVideo, isTrue);
  });

  test('marca ilegível ou incompleta não conta como vídeo mantido', () async {
    rig.workspace.simulateToolOutput('dl-x', 'temp.mp4', [1]);
    for (final text in ['{', '[]', '{"videoPath":"/staging/dl-x/temp.mp4"}']) {
      await rig.workspace.writeTextFile(
        '/staging/dl-x/$retainedSourceManifestName',
        text,
      );

      expect(await rig.retainedSources.recall('dl-x'), isNull, reason: text);
    }
  });
}
