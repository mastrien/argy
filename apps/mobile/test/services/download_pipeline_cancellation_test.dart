import 'dart:async';

import 'package:argy/domain/downloads/download_job_stage.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:argy/domain/media/media_source_provider.dart';

import 'package:argy/services/download_cancel_token.dart';
import 'package:argy/services/drive_http_port.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/download_test_rig.dart';
import '../support/fake_drive_http.dart';
import '../support/wait_until.dart';

void main() {
  late DownloadTestRig rig;

  tearDown(() => rig.close());

  group('cancelamento e falhas de finalização', () {
    const driveUrl = 'https://drive.google.com/file/d/FILE1/view';

    test('cancelar durante o download registra o motivo e limpa', () async {
      rig = await DownloadTestRig.create();
      final token = DownloadCancelToken()..cancel();
      final job = await rig.insertQueuedJob();

      await rig.pipeline.run(job, token);

      final saved = await rig.jobs.getJob(job.id);
      expect(saved.stage, DownloadJobStage.cancelled);
      expect(saved.cancellationReason, userCancellationReason);
      expect(await rig.workspace.stagingDirectoryExists(job.id), isFalse);
      expect(rig.tools.conversions, isEmpty);
    });

    test(
      'cancelar durante a conversão para no próximo progresso e mantém o vídeo',
      () async {
        rig = await DownloadTestRig.create();
        final token = DownloadCancelToken();
        rig.tools.onConvertStart = token.cancel;
        final job = await rig.insertQueuedJob();

        await rig.pipeline.run(job, token);

        final saved = await rig.jobs.getJob(job.id);
        expect(saved.stage, DownloadJobStage.cancelled);
        expect(saved.hasRetainedVideo, isTrue);
        expect(await rig.workspace.stagingDirectoryExists(job.id), isTrue);
        expect(
          await rig.media.listMediaItems(const MediaLibraryFilter()),
          isEmpty,
        );
      },
    );

    test(
      'ferramenta que ignora o cancelamento não indexa mídia nem conclui',
      () async {
        rig = await DownloadTestRig.create();
        final token = DownloadCancelToken();
        rig.tools
          ..ignoresCancellation = true
          ..onConvertStart = token.cancel;
        final job = await rig.insertQueuedJob();

        await rig.pipeline.run(job, token);

        final saved = await rig.jobs.getJob(job.id);
        expect(saved.stage, DownloadJobStage.cancelled);
        expect(
          await rig.media.listMediaItems(const MediaLibraryFilter()),
          isEmpty,
        );
        expect(await rig.workspace.stagingDirectoryExists(job.id), isTrue);
      },
    );

    test(
      'processo morto pelo cancelamento vira cancelado, não falha',
      () async {
        rig = await DownloadTestRig.create();
        final token = DownloadCancelToken();
        rig.tools.onConvertStart = token.cancel;
        final job = await rig.insertQueuedJob();

        await rig.pipeline.run(job, token);

        final saved = await rig.jobs.getJob(job.id);
        expect(saved.stage, DownloadJobStage.cancelled);
        expect(saved.cancellationReason, userCancellationReason);
      },
    );

    test('falha de banco ao finalizar não escapa do pipeline', () async {
      rig = await DownloadTestRig.create();
      rig.tools.onConvertStart = () => unawaited(rig.database.close());
      final job = await rig.insertQueuedJob();

      await expectLater(
        rig.pipeline.run(job, DownloadCancelToken()),
        completes,
      );
    });

    test(
      'cancelar durante o stream do Drive para de gravar e apaga o parcial',
      () async {
        final token = DownloadCancelToken();
        var served = 0;
        Stream<List<int>> body() async* {
          yield mp4Header;
          for (var i = 0; i < 200; i++) {
            served++;
            if (i == 3) token.cancel();
            yield [i];
          }
        }

        rig = await DownloadTestRig.create(
          driveResponses: [
            DriveHttpResponse(
              statusCode: 200,
              contentType: 'video/mp4',
              body: body(),
            ),
          ],
        );
        final job = await rig.insertQueuedJob(
          provider: MediaSourceProvider.googleDrive,
          url: driveUrl,
        );

        await rig.pipeline.run(job, token);

        final saved = await rig.jobs.getJob(job.id);
        expect(saved.stage, DownloadJobStage.cancelled);
        expect(served, lessThan(10));
        expect(await rig.workspace.stagingDirectoryExists(job.id), isFalse);
        expect(rig.tools.conversions, isEmpty);
      },
    );

    test(
      'progresso do Drive aparece no job conforme os bytes chegam',
      () async {
        rig = await DownloadTestRig.create(
          driveResponses: [
            DriveHttpResponse(
              statusCode: 200,
              contentType: 'video/mp4',
              contentLength: 100,
              body: Stream.fromIterable([mp4Header, List.filled(88, 1)]),
            ),
          ],
        );
        final job = await rig.insertQueuedJob(
          provider: MediaSourceProvider.googleDrive,
          url: driveUrl,
        );

        await rig.pipeline.run(job, DownloadCancelToken());

        expect(
          (await rig.jobs.getJob(job.id)).stage,
          DownloadJobStage.completed,
        );
        expect(rig.workspace.writeAttempts, hasLength(1));
      },
    );

    test('link com id inválido falha antes de qualquer rede', () async {
      rig = await DownloadTestRig.create();
      final job = await rig.insertQueuedJob(
        provider: MediaSourceProvider.googleDrive,
        url: 'https://drive.google.com/open?id=a%2F..%2Fx',
      );

      await rig.pipeline.run(job, DownloadCancelToken());

      expect((await rig.jobs.getJob(job.id)).stage, DownloadJobStage.failed);
      expect(rig.http.requested, isEmpty);
    });

    test(
      'cancelar com o stream do Drive parado fecha o cliente e cancela',
      () async {
        final stalled = StreamController<List<int>>();
        rig = await DownloadTestRig.create(
          driveResponses: [
            DriveHttpResponse(
              statusCode: 200,
              contentType: 'video/mp4',
              body: stalled.stream,
            ),
          ],
        );
        rig.http.onClose = () => unawaited(stalled.close());
        final token = DownloadCancelToken();
        final job = await rig.insertQueuedJob(
          provider: MediaSourceProvider.googleDrive,
          url: driveUrl,
        );

        final running = rig.pipeline.run(job, token);
        await waitUntil(() => rig.http.requested.isNotEmpty);
        token.cancel();
        await running.timeout(const Duration(seconds: 5));

        final saved = await rig.jobs.getJob(job.id);
        expect(saved.stage, DownloadJobStage.cancelled);
        expect(saved.cancellationReason, userCancellationReason);
        expect(rig.http.closed, isTrue);
      },
    );

    test('cancelar logo antes da conversão não chama a ferramenta', () async {
      rig = await DownloadTestRig.create();
      final token = DownloadCancelToken();
      rig.tools.onDownloadDone = token.cancel;
      final job = await rig.insertQueuedJob();

      await rig.pipeline.run(job, token);

      expect(rig.tools.conversions, isEmpty);
      expect((await rig.jobs.getJob(job.id)).stage, DownloadJobStage.cancelled);
    });
  });
}
