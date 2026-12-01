import 'dart:async';

import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/downloads/download_job_stage.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:argy/domain/media/media_source_provider.dart';

import 'package:argy/services/download_cancel_token.dart';
import 'package:argy/services/drive_http_port.dart';
import 'package:argy/services/media_tools_port.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/download_test_rig.dart';
import '../support/fake_drive_http.dart';
import '../support/fake_media_tools.dart';
import '../support/wait_until.dart';

void main() {
  late DownloadTestRig rig;

  tearDown(() => rig.close());

  group('YouTube', () {
    test('estágios na ordem exata e limpeza antes de concluir', () async {
      rig = await DownloadTestRig.create();
      final job = await rig.insertQueuedJob();

      await rig.pipeline.run(job, DownloadCancelToken());

      final stages = await rig.stagesOf(job.id);
      expect(stages, [
        DownloadJobStage.validatingSource,
        DownloadJobStage.downloadingTempVideo,
        DownloadJobStage.downloadingTempVideo,
        DownloadJobStage.convertingAudio,
        DownloadJobStage.cleaningTempVideo,
        DownloadJobStage.cleaningTempVideo,
        DownloadJobStage.completed,
      ]);
      final saved = await rig.jobs.getJob(job.id);
      expect(saved.stage, DownloadJobStage.completed);
      expect(saved.progressPercent, 100);
      expect(saved.tempVideoDeleted, isTrue);
      expect(saved.tempVideoBytes, 2048);
      expect(await rig.workspace.stagingDirectoryExists(job.id), isFalse);
    });

    test('a capa vai para fora do staging antes de ele ser apagado', () async {
      rig = await DownloadTestRig.create();
      final job = await rig.insertQueuedJob();

      await rig.pipeline.run(job, DownloadCancelToken());

      final item = (await rig.media.listMediaItems(
        const MediaLibraryFilter(),
      )).single;
      expect(item.coverArtPath, startsWith('/covers/media-1'));
      expect(item.coverArtPath, endsWith('.jpg'));
      expect(rig.workspace.covers.keys, contains(item.coverArtPath));
      expect(item.coverArtPath, isNot(contains('/staging/')));
      expect(
        rig.workspace.files.keys.where((p) => p.startsWith('/staging/')),
        isEmpty,
      );
    });

    test(
      'indexa a mídia com título e categoria automática pela duração',
      () async {
        rig = await DownloadTestRig.create();
        rig.tools.downloadedDurationSeconds = 1201;
        final job = await rig.insertQueuedJob();

        await rig.pipeline.run(job, DownloadCancelToken());

        final item = (await rig.media.listMediaItems(
          const MediaLibraryFilter(),
        )).single;
        expect(item.title, 'Título do vídeo');
        expect(item.author, 'Canal');
        expect(item.category, MediaCategory.podcast);
        expect(item.isCategoryManual, isFalse);
        expect(item.sourceProvider, MediaSourceProvider.youtube);
        expect(item.filePath, startsWith('/storage/emulated/0/Music/Argy/'));
        expect(item.filePath, endsWith('_media-1.mp3'));
        expect((await rig.jobs.getJob(job.id)).resultMediaId, item.id);
      },
    );

    test('sem capa do yt-dlp, extrai um quadro do vídeo', () async {
      rig = await DownloadTestRig.create();
      rig.tools.frameCoverResult = '/staging/dl-x/cover.jpg';
      final job = await rig.insertQueuedJob(id: 'dl-x');

      await rig.pipeline.run(job, DownloadCancelToken());

      expect(
        rig.tools.conversions.single.coverJpgPath,
        '/staging/dl-x/temp.jpg',
      );
    });

    test(
      'falha no download: limpa o temporário e só então marca falha',
      () async {
        rig = await DownloadTestRig.create();
        rig.tools.downloadError = toolFailure('yt-dlp saiu com erro 1');
        final job = await rig.insertQueuedJob();

        await rig.pipeline.run(job, DownloadCancelToken());

        final saved = await rig.jobs.getJob(job.id);
        expect(saved.stage, DownloadJobStage.failed);
        expect(saved.statusMessage, 'yt-dlp saiu com erro 1');
        expect(saved.tempVideoDeleted, isTrue);
        final stages = await rig.stagesOf(job.id);
        expect(stages.last, DownloadJobStage.failed);
        expect(
          stages.indexOf(DownloadJobStage.cleaningTempVideo),
          lessThan(stages.indexOf(DownloadJobStage.failed)),
        );
        expect(
          await rig.media.listMediaItems(const MediaLibraryFilter()),
          isEmpty,
        );
      },
    );

    test(
      'o diagnóstico da ferramenta vai para o histórico, não para o aviso',
      () async {
        rig = await DownloadTestRig.create();
        rig.tools.downloadError = const ArgyToolExecutionError(
          'Falha em runYtDlp: ERROR: 403',
          diagnostics: ['WARNING: formatos ignorados', 'ERROR: 403'],
        );
        final job = await rig.insertQueuedJob();

        await rig.pipeline.run(job, DownloadCancelToken());

        final saved = await rig.jobs.getJob(job.id);
        expect(saved.stage, DownloadJobStage.failed);
        expect(saved.statusMessage, 'Falha em runYtDlp: ERROR: 403');
        final messages = [
          for (final event in await rig.jobs.listEvents(job.id)) event.message,
        ];
        expect(
          messages,
          contains('Diagnóstico:\nWARNING: formatos ignorados\nERROR: 403'),
        );
      },
    );

    test('cancelamento não registra diagnóstico do processo morto', () async {
      rig = await DownloadTestRig.create();
      final token = DownloadCancelToken();
      rig.tools.downloadError = const ArgyToolExecutionError(
        'morto',
        diagnostics: ['ERROR: interrompido'],
      );
      rig.tools.ignoresCancellation = true;
      rig.tools.downloadGate = Completer<void>();
      final job = await rig.insertQueuedJob();
      final run = rig.pipeline.run(job, token);
      await waitUntil(() => rig.tools.downloadStarts.isNotEmpty);

      token.cancel();
      rig.tools.downloadGate!.complete();
      await run;

      expect((await rig.jobs.getJob(job.id)).stage, DownloadJobStage.cancelled);
      final events = await rig.jobs.listEvents(job.id);
      expect(events.any((e) => e.message.startsWith('Diagnóstico')), isFalse);
    });

    test('falha na conversão mantém o vídeo e não cria mídia', () async {
      rig = await DownloadTestRig.create();
      rig.tools.convertError = toolFailure('ffmpeg falhou');
      final job = await rig.insertQueuedJob();

      await rig.pipeline.run(job, DownloadCancelToken());

      expect((await rig.jobs.getJob(job.id)).stage, DownloadJobStage.failed);
      expect(await rig.workspace.stagingDirectoryExists(job.id), isTrue);
      expect(
        await rig.media.listMediaItems(const MediaLibraryFilter()),
        isEmpty,
      );
    });

    test('erro inesperado também vira falha explicada', () async {
      rig = await DownloadTestRig.create();
      rig.tools.downloadError = StateError('boom');
      final job = await rig.insertQueuedJob();

      await rig.pipeline.run(job, DownloadCancelToken());

      final saved = await rig.jobs.getJob(job.id);
      expect(saved.stage, DownloadJobStage.failed);
      expect(saved.statusMessage, contains('Falha inesperada'));
    });

    test(
      'se apagar o temporário falhar, a UI não afirma que foi apagado',
      () async {
        rig = await DownloadTestRig.create();
        rig.workspace.failsOnDelete = true;
        final job = await rig.insertQueuedJob();

        await rig.pipeline.run(job, DownloadCancelToken());

        final saved = await rig.jobs.getJob(job.id);
        expect(saved.stage, DownloadJobStage.completed);
        expect(saved.tempVideoDeleted, isFalse);
        final messages = [
          for (final event in await rig.jobs.listEvents(job.id)) event.message,
        ];
        expect(messages.any((m) => m.startsWith('Falha ao apagar')), isTrue);
      },
    );
  });

  test(
    'o token do job chega às ferramentas de download e de conversão',
    () async {
      rig = await DownloadTestRig.create();
      final token = DownloadCancelToken();
      final job = await rig.insertQueuedJob();

      await rig.pipeline.run(job, token);

      expect(rig.tools.downloadTokens.single, same(token));
      expect(rig.tools.conversionTokens.single, same(token));
    },
  );

  group('Google Drive', () {
    const driveUrl = 'https://drive.google.com/file/d/FILE1/view';

    test(
      'não-vídeo cancela de imediato, sem temporário nem etapa de limpeza',
      () async {
        rig = await DownloadTestRig.create(
          driveResponses: [htmlResponse('<html>Entrar</html>')],
        );
        final job = await rig.insertQueuedJob(
          provider: MediaSourceProvider.googleDrive,
          url: driveUrl,
        );

        await rig.pipeline.run(job, DownloadCancelToken());

        final saved = await rig.jobs.getJob(job.id);
        expect(saved.stage, DownloadJobStage.cancelled);
        expect(saved.cancellationReason, contains('exige login'));
        expect(saved.tempVideoPath, isNull);
        expect(rig.workspace.writeAttempts, isEmpty);
        expect(
          await rig.stagesOf(job.id),
          isNot(contains(DownloadJobStage.cleaningTempVideo)),
        );
        expect(rig.http.requested.single.queryParameters, {
          'export': 'download',
          'id': 'FILE1',
        });
      },
    );

    test(
      'vídeo válido: grava, inspeciona, converte, limpa e conclui',
      () async {
        rig = await DownloadTestRig.create(
          driveResponses: [
            driveResponse(
              contentType: 'video/mp4',
              disposition: 'attachment; filename="Aula 1.mp4"',
              chunks: [
                mp4Header,
                [1, 2, 3],
              ],
            ),
          ],
        );
        rig.tools.frameCoverResult = '/staging/dl-x/cover.jpg';
        final job = await rig.insertQueuedJob(
          provider: MediaSourceProvider.googleDrive,
          url: driveUrl,
        );

        await rig.pipeline.run(job, DownloadCancelToken());

        final saved = await rig.jobs.getJob(job.id);
        expect(saved.stage, DownloadJobStage.completed);
        expect(saved.tempVideoBytes, mp4Header.length + 3);
        expect(saved.tempVideoDeleted, isTrue);
        final item = (await rig.media.listMediaItems(
          const MediaLibraryFilter(),
        )).single;
        expect(item.title, 'Aula 1');
        expect(item.author, 'Google Drive');
        expect(item.durationSeconds, 300);
        expect(item.coverArtPath, startsWith('/covers/'));
        final stages = await rig.stagesOf(job.id);
        expect(
          stages.indexOf(DownloadJobStage.cleaningTempVideo),
          lessThan(stages.indexOf(DownloadJobStage.completed)),
        );
      },
    );

    test('a retomada de uma queda aparece no histórico', () async {
      rig = await DownloadTestRig.create(
        driveResponses: [
          DriveHttpResponse(
            statusCode: 200,
            contentType: 'video/mp4',
            contentLength: mp4Header.length + 1,
            body: Stream.value(mp4Header),
          ),
          DriveHttpResponse(
            statusCode: 206,
            contentRange: 'bytes 12-12/13',
            body: Stream.value([1]),
          ),
        ],
      );
      final job = await rig.insertQueuedJob(
        provider: MediaSourceProvider.googleDrive,
        url: driveUrl,
      );

      await rig.pipeline.run(job, DownloadCancelToken());

      final saved = await rig.jobs.getJob(job.id);
      expect(saved.stage, DownloadJobStage.completed);
      expect(saved.tempVideoBytes, 13);
      final messages = [
        for (final event in await rig.jobs.listEvents(job.id)) event.message,
      ];
      expect(
        messages,
        contains(
          'Conexão interrompida após 12 bytes. Tentativa 2 em andamento.',
        ),
      );
    });

    test('ffprobe sem trilha de vídeo cancela e apaga o temporário', () async {
      rig = await DownloadTestRig.create(
        driveResponses: [
          driveResponse(contentType: 'video/mp4', chunks: [mp4Header]),
        ],
      );
      rig.tools.inspection = const VideoInspection(
        hasVideoStream: false,
        durationSeconds: 10,
      );
      final job = await rig.insertQueuedJob(
        provider: MediaSourceProvider.googleDrive,
        url: driveUrl,
      );

      await rig.pipeline.run(job, DownloadCancelToken());

      final saved = await rig.jobs.getJob(job.id);
      expect(saved.stage, DownloadJobStage.cancelled);
      expect(saved.cancellationReason, contains('não possui trilha de vídeo'));
      expect(saved.tempVideoDeleted, isTrue);
      expect(rig.tools.conversions, isEmpty);
      expect(await rig.workspace.stagingDirectoryExists(job.id), isFalse);
    });
  });
}
