import 'dart:async';

import 'package:argy/domain/argy_error.dart';
import 'package:argy/services/drive_http_port.dart';
import 'package:argy/services/google_drive_fetch_outcome.dart';
import 'package:argy/services/interrupted_download_retry.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/drive_resume_fixtures.dart';
import '../support/drive_resume_harness.dart';
import '../support/fake_drive_http.dart';

void main() {
  late DriveResumeHarness harness;

  setUp(() => harness = DriveResumeHarness());

  void expectWholeVideo(GoogleDriveFetchOutcome outcome) {
    final downloaded = outcome as GoogleDriveVideoDownloaded;
    expect(downloaded.bytesWritten, wholeDriveVideo.length);
    expect(downloaded.fileName, 'Aula.mp4');
    expect(harness.workspace.files[driveResumeTempPath], wholeDriveVideo);
  }

  group('retomada', () {
    test('continua do byte onde a conexão caiu', () async {
      final http = FakeDriveHttp([
        droppedDriveResponse(14),
        driveTailResponse(14),
      ]);

      expectWholeVideo(await harness.fetch(http));

      expect(http.rangeStarts, [0, 14]);
      expect(harness.retries, [(2, 14)]);
      expect(harness.waits, [interruptedDownloadDelays.first]);
      expect(harness.progress, orderedEquals([...harness.progress]..sort()));
      expect(harness.progress.last, 100);
    });

    test('corpo que acaba cedo, sem erro, também é retomado', () async {
      final http = FakeDriveHttp([
        DriveHttpResponse(
          statusCode: 200,
          contentType: 'video/mp4',
          contentDisposition: 'attachment; filename="Aula.mp4"',
          contentLength: wholeDriveVideo.length,
          body: Stream.value(wholeDriveVideo.sublist(0, 13)),
        ),
        driveTailResponse(13),
      ]);

      expectWholeVideo(await harness.fetch(http));

      expect(http.rangeStarts, [0, 13]);
    });

    test('um trecho que também acaba cedo continua do novo ponto', () async {
      final http = FakeDriveHttp([
        droppedDriveResponse(13),
        driveTailResponse(13, body: wholeDriveVideo.sublist(13, 16)),
        driveTailResponse(16),
      ]);

      expectWholeVideo(await harness.fetch(http));

      expect(http.rangeStarts, [0, 13, 16]);
    });

    test('servidor que ignora o Range regrava do zero, sem duplicar', () async {
      final http = FakeDriveHttp([
        droppedDriveResponse(14),
        wholeDriveResponse(),
      ]);

      final outcome = await harness.fetch(http);

      expect(harness.workspace.files[driveResumeTempPath], wholeDriveVideo);
      expect(
        (outcome as GoogleDriveVideoDownloaded).bytesWritten,
        wholeDriveVideo.length,
      );
    });

    for (final (label, bad) in [
      ('começa em outro byte', driveTailResponse(14, start: 12)),
      ('tem outro tamanho total', driveTailResponse(14, total: 99)),
      ('responde 416', driveResponse(statusCode: 416)),
    ]) {
      test('trecho que $label é descartado e recomeça do zero', () async {
        final http = FakeDriveHttp([
          droppedDriveResponse(14),
          bad,
          wholeDriveResponse(),
        ]);

        await harness.fetch(http);

        expect(http.rangeStarts, [0, 14, 0]);
        expect(harness.workspace.files[driveResumeTempPath], wholeDriveVideo);
      });
    }

    for (final (label, refusal) in [
      ('HTTP 403', driveResponse(statusCode: 403)),
      ('página de cota', htmlResponse('<html>Quota excedida</html>')),
      (
        'resposta 200 que não é vídeo',
        driveResponse(
          contentType: 'application/json',
          chunks: ['{"error":"quota"}'.codeUnits],
        ),
      ),
    ]) {
      test('$label na retomada é passageiro e preserva o parcial', () async {
        final http = FakeDriveHttp([
          droppedDriveResponse(14),
          refusal,
          driveTailResponse(14),
        ]);

        expectWholeVideo(await harness.fetch(http));

        expect(http.rangeStarts, [0, 14, 14]);
      });
    }

    for (final (label, unusable, refusal) in [
      (
        '416 e depois 503',
        driveResponse(statusCode: 416),
        driveResponse(statusCode: 503),
      ),
      (
        'trecho errado e depois página de cota',
        driveTailResponse(14, start: 12),
        htmlResponse('<html>Quota excedida</html>'),
      ),
      (
        'trecho errado e depois arquivo vazio',
        driveTailResponse(14, start: 12),
        driveResponse(contentType: 'video/mp4'),
      ),
    ]) {
      test('$label não vira "não é um vídeo"', () async {
        final http = FakeDriveHttp([
          droppedDriveResponse(14),
          unusable,
          refusal,
          wholeDriveResponse(),
        ]);

        final outcome = await harness.fetch(http);

        expect(outcome, isA<GoogleDriveVideoDownloaded>());
        expect(http.rangeStarts, [0, 14, 0, 0]);
        expect(harness.workspace.files[driveResumeTempPath], wholeDriveVideo);
      });
    }

    test(
      'recusa persistente após o descarte termina em erro de rede',
      () async {
        final http = FakeDriveHttp([
          droppedDriveResponse(14),
          driveResponse(statusCode: 416),
          for (var i = 0; i < 5; i++) driveResponse(statusCode: 503),
        ]);

        await expectLater(
          harness.fetch(http),
          throwsA(isA<ArgyNetworkError>()),
        );
      },
    );

    test('bytes a mais descartam o parcial e recomeçam', () async {
      final http = FakeDriveHttp([
        droppedDriveResponse(14),
        driveTailResponse(14, body: [...wholeDriveVideo.sublist(14), 99]),
        wholeDriveResponse(),
      ]);

      await harness.fetch(http);

      expect(http.rangeStarts, [0, 14, 0]);
      expect(harness.workspace.files[driveResumeTempPath], wholeDriveVideo);
    });

    test('outro status com Content-Range válido não é anexado', () async {
      final http = FakeDriveHttp([
        droppedDriveResponse(14),
        DriveHttpResponse(
          statusCode: 403,
          contentRange: 'bytes 14-19/20',
          body: Stream.value([7, 7, 7, 7, 7, 7]),
        ),
        driveTailResponse(14),
      ]);

      expectWholeVideo(await harness.fetch(http));

      expect(http.rangeStarts, [0, 14, 14]);
    });

    test('o corpo de um trecho recusado é abandonado', () async {
      var wasCancelled = false;
      final unread = StreamController<List<int>>(
        onCancel: () => wasCancelled = true,
      );
      final http = FakeDriveHttp([
        droppedDriveResponse(14),
        DriveHttpResponse(
          statusCode: 206,
          contentRange: 'bytes 0-19/20',
          body: unread.stream,
        ),
        wholeDriveResponse(),
      ]);

      await harness.fetch(http);

      expect(wasCancelled, isTrue);
    });

    for (final (label, makeBody) in <(String, Stream<List<int>> Function())>[
      ('cai', () => streamDroppingAfter(wholeDriveVideo.sublist(14, 16))),
      ('para de responder', () => StreamController<List<int>>().stream),
    ]) {
      test('trecho retomado que $label também é retomado', () async {
        final http = FakeDriveHttp([
          droppedDriveResponse(14),
          DriveHttpResponse(
            statusCode: 206,
            contentRange: 'bytes 14-19/20',
            body: makeBody(),
          ),
          driveTailResponse(label == 'cai' ? 16 : 14),
        ]);

        expectWholeVideo(
          await harness
              .fetch(http, stallLimit: const Duration(milliseconds: 50))
              .timeout(const Duration(seconds: 5)),
        );
      });
    }

    test('arquivo grande repete a confirmação pedindo o trecho', () async {
      final http = FakeDriveHttp([
        htmlResponse(virusWarningHtml),
        droppedDriveResponse(14),
        htmlResponse(virusWarningHtml),
        driveTailResponse(14),
      ]);

      final outcome = await harness.fetch(http);

      expectWholeVideo(outcome);
      expect(
        (outcome as GoogleDriveVideoDownloaded).confirmedVirusScan,
        isTrue,
      );
      expect(http.rangeStarts, [0, 0, 14, 14]);
    });

    test('conexão parada além do limite conta como queda', () async {
      final stalled = StreamController<List<int>>()
        ..add(wholeDriveVideo.sublist(0, 14));
      addTearDown(stalled.close);
      final http = FakeDriveHttp([
        DriveHttpResponse(
          statusCode: 200,
          contentType: 'video/mp4',
          contentDisposition: 'attachment; filename="Aula.mp4"',
          contentLength: wholeDriveVideo.length,
          body: stalled.stream,
        ),
        driveTailResponse(14),
      ]);

      expectWholeVideo(
        await harness.fetch(http, stallLimit: const Duration(milliseconds: 50)),
      );
    });
  });
}
