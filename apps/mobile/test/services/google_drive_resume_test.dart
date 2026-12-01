import 'dart:async';

import 'package:argy/domain/argy_error.dart';
import 'package:argy/services/download_cancel_token.dart';
import 'package:argy/services/drive_http_port.dart';
import 'package:argy/services/google_drive_fetch_outcome.dart';
import 'package:argy/services/google_drive_video_fetcher.dart';
import 'package:argy/services/interrupted_download_retry.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_drive_http.dart';
import '../support/in_memory_download_workspace.dart';

final Uri _url = Uri.parse('https://drive.google.com/uc?id=FILE1');
const String _temp = '/staging/j1/drive_FILE1.mp4';
final List<int> _whole = [...mp4Header, 1, 2, 3, 4, 5, 6, 7, 8];

Stream<List<int>> _dropAfter(List<int> bytes) async* {
  yield bytes;
  throw Exception('Connection closed while receiving data');
}

/// Primeira resposta: manda `sent` bytes de `_whole` e cai.
DriveHttpResponse _dropped(int sent, {int? total}) => DriveHttpResponse(
  statusCode: 200,
  contentType: 'video/mp4',
  contentDisposition: 'attachment; filename="Aula.mp4"',
  contentLength: total ?? _whole.length,
  body: _dropAfter(_whole.sublist(0, sent)),
);

DriveHttpResponse _tail(int from, {int? start, int? total, List<int>? body}) =>
    DriveHttpResponse(
      statusCode: 206,
      contentType: 'video/mp4',
      contentRange:
          'bytes ${start ?? from}-${(total ?? _whole.length) - 1}/'
          '${total ?? _whole.length}',
      body: Stream.value(body ?? _whole.sublist(from)),
    );

DriveHttpResponse _full() => DriveHttpResponse(
  statusCode: 200,
  contentType: 'video/mp4',
  contentLength: _whole.length,
  body: Stream.value(_whole),
);

void main() {
  late InMemoryDownloadWorkspace workspace;
  late List<Duration> waits;
  late List<(int, int)> retries;
  late List<int> progress;

  setUp(() {
    workspace = InMemoryDownloadWorkspace();
    waits = [];
    retries = [];
    progress = [];
  });

  Future<GoogleDriveFetchOutcome> fetch(
    FakeDriveHttp http, {
    DownloadCancelToken? token,
    Future<void> Function(Duration)? wait,
    Duration stallLimit = driveStallLimit,
  }) =>
      GoogleDriveVideoFetcher(
        () => http,
        workspace,
        wait: wait ?? (delay) async => waits.add(delay),
        stallLimit: stallLimit,
      ).fetch(
        _url,
        _temp,
        cancelToken: token ?? DownloadCancelToken(),
        onProgress: progress.add,
        onRetry: (attempt, bytes) async => retries.add((attempt, bytes)),
      );

  void expectWholeVideo(GoogleDriveFetchOutcome outcome) {
    final downloaded = outcome as GoogleDriveVideoDownloaded;
    expect(downloaded.bytesWritten, _whole.length);
    expect(downloaded.fileName, 'Aula.mp4');
    expect(workspace.files[_temp], _whole);
  }

  group('retomada', () {
    test('continua do byte onde a conexão caiu', () async {
      final http = FakeDriveHttp([_dropped(14), _tail(14)]);

      expectWholeVideo(await fetch(http));

      expect(http.rangeStarts, [0, 14]);
      expect(retries, [(2, 14)]);
      expect(waits, [interruptedDownloadDelays.first]);
      expect(progress, orderedEquals([...progress]..sort()));
      expect(progress.last, 100);
    });

    test('corpo que acaba cedo, sem erro, também é retomado', () async {
      final http = FakeDriveHttp([
        DriveHttpResponse(
          statusCode: 200,
          contentType: 'video/mp4',
          contentDisposition: 'attachment; filename="Aula.mp4"',
          contentLength: _whole.length,
          body: Stream.value(_whole.sublist(0, 13)),
        ),
        _tail(13),
      ]);

      expectWholeVideo(await fetch(http));

      expect(http.rangeStarts, [0, 13]);
    });

    test('um trecho que também acaba cedo continua do novo ponto', () async {
      final http = FakeDriveHttp([
        _dropped(13),
        _tail(13, body: _whole.sublist(13, 16)),
        _tail(16),
      ]);

      expectWholeVideo(await fetch(http));

      expect(http.rangeStarts, [0, 13, 16]);
    });

    test('servidor que ignora o Range regrava do zero, sem duplicar', () async {
      final http = FakeDriveHttp([_dropped(14), _full()]);

      final outcome = await fetch(http);

      expect(workspace.files[_temp], _whole);
      expect(
        (outcome as GoogleDriveVideoDownloaded).bytesWritten,
        _whole.length,
      );
    });

    for (final (label, bad) in [
      ('começa em outro byte', _tail(14, start: 12)),
      ('tem outro tamanho total', _tail(14, total: 99)),
      ('responde 416', driveResponse(statusCode: 416)),
    ]) {
      test('trecho que $label é descartado e recomeça do zero', () async {
        final http = FakeDriveHttp([_dropped(14), bad, _full()]);

        await fetch(http);

        expect(http.rangeStarts, [0, 14, 0]);
        expect(workspace.files[_temp], _whole);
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
        final http = FakeDriveHttp([_dropped(14), refusal, _tail(14)]);

        expectWholeVideo(await fetch(http));

        expect(http.rangeStarts, [0, 14, 14]);
      });
    }

    test('arquivo grande repete a confirmação pedindo o trecho', () async {
      final http = FakeDriveHttp([
        htmlResponse(virusWarningHtml),
        _dropped(14),
        htmlResponse(virusWarningHtml),
        _tail(14),
      ]);

      final outcome = await fetch(http);

      expectWholeVideo(outcome);
      expect(
        (outcome as GoogleDriveVideoDownloaded).confirmedVirusScan,
        isTrue,
      );
      expect(http.rangeStarts, [0, 0, 14, 14]);
    });

    test('conexão parada além do limite conta como queda', () async {
      final stalled = StreamController<List<int>>()..add(_whole.sublist(0, 14));
      addTearDown(stalled.close);
      final http = FakeDriveHttp([
        DriveHttpResponse(
          statusCode: 200,
          contentType: 'video/mp4',
          contentDisposition: 'attachment; filename="Aula.mp4"',
          contentLength: _whole.length,
          body: stalled.stream,
        ),
        _tail(14),
      ]);

      expectWholeVideo(
        await fetch(http, stallLimit: const Duration(milliseconds: 50)),
      );
    });
  });

  group('limites', () {
    List<DriveHttpResponse> refusals(int count) => [
      for (var i = 0; i < count; i++) driveResponse(statusCode: 503),
    ];

    test('desiste após 5 falhas seguidas sem avanço', () async {
      final http = FakeDriveHttp([_dropped(14), ...refusals(5)]);

      await expectLater(fetch(http), throwsA(isA<ArgyNetworkError>()));

      expect(http.requested, hasLength(6));
      expect(waits, interruptedDownloadDelays);
    });

    test('cancelar durante a espera encerra sem nova requisição', () async {
      final token = DownloadCancelToken();
      final never = Completer<void>();
      final http = FakeDriveHttp([_dropped(14)]);

      final running = fetch(
        http,
        token: token,
        wait: (_) {
          scheduleMicrotask(token.cancel);
          return never.future;
        },
      );

      await expectLater(
        running.timeout(const Duration(seconds: 2)),
        throwsA(isA<DownloadCancelled>()),
      );
      expect(http.requested, hasLength(1));
      expect(http.closed, isTrue);
    });

    test('falha de disco não é repetida', () async {
      workspace.writeError = const ArgyPersistenceError('disco cheio');
      final http = FakeDriveHttp([_full()]);

      await expectLater(fetch(http), throwsA(isA<ArgyPersistenceError>()));

      expect(http.requested, hasLength(1));
      expect(waits, isEmpty);
    });
  });

  group('política de repetição', () {
    Future<int> attemptsUntilGivingUp(int Function(int attempt) bytes) async {
      var attempts = 0;
      await expectLater(
        retryInterruptedDownload<void>(
          attempt: () async {
            attempts++;
            throw const ArgyNetworkError('caiu');
          },
          bytesOnDisk: () async => bytes(attempts),
          onRetry: (_, _) async {},
          cancelToken: DownloadCancelToken(),
          wait: (_) async {},
        ),
        throwsA(isA<ArgyNetworkError>()),
      );
      return attempts;
    }

    test('sem avanço são 6 tentativas', () async {
      expect(await attemptsUntilGivingUp((_) => 0), 6);
    });

    test('avanço menor que 1 MB a cada vez não zera a contagem', () async {
      expect(
        await attemptsUntilGivingUp((attempt) => attempt * 1000),
        lessThan(maxDownloadAttempts),
      );
    });

    test('com avanço real, só o teto total encerra', () async {
      expect(
        await attemptsUntilGivingUp(
          (attempt) => attempt * minRetryProgressBytes,
        ),
        maxDownloadAttempts,
      );
    });
  });
}
