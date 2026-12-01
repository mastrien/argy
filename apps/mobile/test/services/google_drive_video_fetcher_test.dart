import 'dart:async';

import 'package:argy/services/download_cancel_token.dart';
import 'package:argy/services/drive_http_port.dart';
import 'package:argy/services/google_drive_fetch_outcome.dart';
import 'package:argy/services/google_drive_video_fetcher.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_drive_http.dart';
import '../support/in_memory_download_workspace.dart';

final Uri _url = Uri.parse(
  'https://drive.google.com/uc?export=download&id=FILE1',
);
const String _temp = '/staging/j1/drive_FILE1.mp4';

Future<(GoogleDriveFetchOutcome, InMemoryDownloadWorkspace, FakeDriveHttp)>
_fetch(List<DriveHttpResponseSpec> specs) async {
  final workspace = InMemoryDownloadWorkspace();
  final http = FakeDriveHttp([for (final spec in specs) spec()]);
  final outcome = await GoogleDriveVideoFetcher(
    () => http,
    workspace,
  ).fetch(_url, _temp, cancelToken: DownloadCancelToken(), onProgress: (_) {});
  return (outcome, workspace, http);
}

typedef DriveHttpResponseSpec = DriveHttpResponse Function();

void main() {
  group('rejeição sem gravar nada no disco', () {
    test('página HTML de login que não é aviso de vírus', () async {
      final (outcome, workspace, http) = await _fetch([
        () => htmlResponse('<html>Faça login para continuar</html>'),
      ]);

      expect(outcome, isA<GoogleDriveRejectedNonVideo>());
      expect(
        (outcome as GoogleDriveRejectedNonVideo).reason,
        contains('exige login'),
      );
      expect(workspace.writeAttempts, isEmpty);
      expect(http.requested, hasLength(1));
    });

    test('HTTP de erro (Drive privado ou removido)', () async {
      final (outcome, workspace, _) = await _fetch([
        () => driveResponse(statusCode: 404, contentType: 'text/html'),
      ]);

      expect(
        (outcome as GoogleDriveRejectedNonVideo).reason,
        contains('HTTP 404'),
      );
      expect(workspace.writeAttempts, isEmpty);
    });

    test('PDF ou outro tipo que não é vídeo', () async {
      final (outcome, workspace, _) = await _fetch([
        () => driveResponse(
          contentType: 'application/pdf',
          chunks: ['%PDF-1.7 fake'.codeUnits],
        ),
      ]);

      expect(
        (outcome as GoogleDriveRejectedNonVideo).reason,
        allOf(contains('não é um vídeo'), contains('application/pdf')),
      );
      expect(workspace.writeAttempts, isEmpty);
    });

    test('corpo vazio', () async {
      final (outcome, workspace, _) = await _fetch([
        () => driveResponse(contentType: 'video/mp4'),
      ]);

      expect(
        (outcome as GoogleDriveRejectedNonVideo).reason,
        contains('vazio'),
      );
      expect(workspace.writeAttempts, isEmpty);
    });

    test('octet-stream com assinatura que não é de vídeo', () async {
      final (outcome, workspace, _) = await _fetch([
        () => driveResponse(
          contentType: 'application/octet-stream',
          chunks: ['PK\u0003\u0004 zip zip zip'.codeUnits],
        ),
      ]);

      expect(outcome, isA<GoogleDriveRejectedNonVideo>());
      expect(workspace.writeAttempts, isEmpty);
    });

    test('confirmação de vírus que devolve HTML de novo', () async {
      final (outcome, workspace, http) = await _fetch([
        () => htmlResponse(virusWarningHtml),
        () => htmlResponse('<html>Quota excedida</html>'),
      ]);

      expect(outcome, isA<GoogleDriveRejectedNonVideo>());
      expect(http.requested, hasLength(2));
      expect(workspace.writeAttempts, isEmpty);
    });
  });

  group('aceitação', () {
    test('Content-Type video/* grava e informa o nome do arquivo', () async {
      final (outcome, workspace, _) = await _fetch([
        () => driveResponse(
          contentType: 'video/mp4',
          disposition: 'attachment; filename="Aula 1.mp4"',
          chunks: [
            [1, 2, 3],
            [4, 5],
          ],
        ),
      ]);

      final downloaded = outcome as GoogleDriveVideoDownloaded;
      expect(downloaded.fileName, 'Aula 1.mp4');
      expect(downloaded.bytesWritten, 5);
      expect(downloaded.confirmedVirusScan, isFalse);
      expect(workspace.files[_temp], [1, 2, 3, 4, 5]);
    });

    test(
      'octet-stream em chunks menores que 12 bytes acumula antes de checar',
      () async {
        final chunks = [
          mp4Header.sublist(0, 3),
          mp4Header.sublist(3, 6),
          mp4Header.sublist(6, 9),
          mp4Header.sublist(9),
          [0xAA, 0xBB],
        ];
        final (outcome, workspace, _) = await _fetch([
          () => driveResponse(
            contentType: 'application/octet-stream',
            chunks: chunks,
          ),
        ]);

        expect(outcome, isA<GoogleDriveVideoDownloaded>());
        expect(workspace.files[_temp], [...mp4Header, 0xAA, 0xBB]);
      },
    );

    test('octet-stream cuja assinatura só fecha no 12º byte (AVI)', () async {
      final avi = [...'RIFF'.codeUnits, 0, 0, 0, 0, ...'AVI '.codeUnits, 1, 2];
      final (outcome, _, _) = await _fetch([
        () => driveResponse(
          contentType: 'application/octet-stream',
          chunks: [avi.sublist(0, 8), avi.sublist(8)],
        ),
      ]);

      expect(outcome, isA<GoogleDriveVideoDownloaded>());
    });

    test(
      'arquivo grande: segue o formulário de vírus com confirm e uuid',
      () async {
        final (outcome, workspace, http) = await _fetch([
          () => htmlResponse(virusWarningHtml),
          () => driveResponse(contentType: 'video/mp4', chunks: [mp4Header]),
        ]);

        final downloaded = outcome as GoogleDriveVideoDownloaded;
        expect(downloaded.confirmedVirusScan, isTrue);
        expect(http.requested, hasLength(2));
        expect(http.requested.last.host, 'drive.usercontent.google.com');
        expect(http.requested.last.queryParameters, {
          'id': 'FILE1',
          'confirm': 't',
          'uuid': 'abc-123',
        });
        expect(workspace.files[_temp], mp4Header);
      },
    );
  });

  group('cancelamento, progresso e ciclo de vida do cliente', () {
    Future<GoogleDriveFetchOutcome> run(
      FakeDriveHttp http,
      InMemoryDownloadWorkspace workspace, {
      DownloadCancelToken? token,
      void Function(int)? onProgress,
    }) => GoogleDriveVideoFetcher(() => http, workspace).fetch(
      _url,
      _temp,
      cancelToken: token ?? DownloadCancelToken(),
      onProgress: onProgress ?? (_) {},
    );

    test('cancelar no meio do stream interrompe a gravação', () async {
      final token = DownloadCancelToken();
      var chunksServed = 0;
      Stream<List<int>> body() async* {
        yield mp4Header;
        for (var i = 0; i < 100; i++) {
          chunksServed++;
          if (i == 2) token.cancel();
          yield [i];
        }
      }

      final http = FakeDriveHttp([
        DriveHttpResponse(
          statusCode: 200,
          contentType: 'video/mp4',
          body: body(),
        ),
      ]);
      final workspace = InMemoryDownloadWorkspace();

      await expectLater(
        run(http, workspace, token: token),
        throwsA(isA<DownloadCancelled>()),
      );
      expect(chunksServed, lessThan(10));
      expect(http.closed, isTrue);
    });

    test('informa o progresso por bytes quando há Content-Length', () async {
      final seen = <int>[];
      final http = FakeDriveHttp([
        DriveHttpResponse(
          statusCode: 200,
          contentType: 'video/mp4',
          contentLength: 20,
          body: Stream.fromIterable([
            mp4Header,
            [1, 2, 3, 4],
            [5, 6, 7, 8],
          ]),
        ),
      ]);

      await run(http, InMemoryDownloadWorkspace(), onProgress: seen.add);

      expect(seen, [60, 80, 100]);
    });

    test('sem Content-Length não inventa progresso', () async {
      final seen = <int>[];
      final http = FakeDriveHttp([
        driveResponse(
          contentType: 'video/mp4',
          chunks: [
            mp4Header,
            [1],
          ],
        ),
      ]);

      await run(http, InMemoryDownloadWorkspace(), onProgress: seen.add);

      expect(seen, isEmpty);
    });

    test('cada busca usa um cliente novo e fecha o seu', () async {
      final clients = <FakeDriveHttp>[];
      final fetcher = GoogleDriveVideoFetcher(() {
        final client = FakeDriveHttp([
          driveResponse(contentType: 'video/mp4', chunks: [mp4Header]),
        ]);
        clients.add(client);
        return client;
      }, InMemoryDownloadWorkspace());

      for (var i = 0; i < 2; i++) {
        await fetcher.fetch(
          _url,
          _temp,
          cancelToken: DownloadCancelToken(),
          onProgress: (_) {},
        );
      }

      expect(clients, hasLength(2));
      expect(identical(clients[0], clients[1]), isFalse);
      expect(clients.every((client) => client.closed), isTrue);
    });

    test('resposta de erro tem o corpo descartado', () async {
      var listened = false;
      late final StreamController<List<int>> controller;
      controller = StreamController<List<int>>(
        onListen: () {
          listened = true;
          unawaited(controller.close());
        },
      );
      final http = FakeDriveHttp([
        DriveHttpResponse(statusCode: 403, body: controller.stream),
      ]);

      final outcome = await run(http, InMemoryDownloadWorkspace());

      expect(outcome, isA<GoogleDriveRejectedNonVideo>());
      expect(listened, isTrue);
    });
  });
}
