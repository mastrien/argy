import 'dart:async';

import 'package:argy/domain/argy_error.dart';
import 'package:argy/services/download_cancel_token.dart';
import 'package:argy/services/drive_http_port.dart';
import 'package:argy/services/interrupted_download_retry.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/drive_resume_fixtures.dart';
import '../support/drive_resume_harness.dart';
import '../support/fake_drive_http.dart';

void main() {
  late DriveResumeHarness harness;

  setUp(() => harness = DriveResumeHarness());

  group('limites', () {
    List<DriveHttpResponse> refusals(int count) => [
      for (var i = 0; i < count; i++) driveResponse(statusCode: 503),
    ];

    test('desiste após 5 falhas seguidas sem avanço', () async {
      final http = FakeDriveHttp([droppedDriveResponse(14), ...refusals(5)]);

      await expectLater(harness.fetch(http), throwsA(isA<ArgyNetworkError>()));

      expect(http.requested, hasLength(6));
      expect(harness.waits, interruptedDownloadDelays);
    });

    test('cancelar durante a espera encerra sem nova requisição', () async {
      final token = DownloadCancelToken();
      final never = Completer<void>();
      final http = FakeDriveHttp([droppedDriveResponse(14)]);

      final running = harness.fetch(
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
      harness.workspace.writeError = const ArgyPersistenceError('disco cheio');
      final http = FakeDriveHttp([wholeDriveResponse()]);

      await expectLater(
        harness.fetch(http),
        throwsA(isA<ArgyPersistenceError>()),
      );

      expect(http.requested, hasLength(1));
      expect(harness.waits, isEmpty);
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
