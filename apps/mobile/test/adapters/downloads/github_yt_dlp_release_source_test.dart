import 'dart:async';
import 'dart:io';

import 'package:argy/adapters/downloads/github_yt_dlp_release_source.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:flutter_test/flutter_test.dart';

// Sem o binding de widgets, que responde 400 a qualquer requisição.
void main() {
  late Directory directory;

  setUp(() => directory = Directory.systemTemp.createTempSync('argy-ytdlp-'));
  tearDown(() => directory.deleteSync(recursive: true));

  group('GitHubYtDlpReleaseSource', () {
    late HttpServer server;
    final requested = <String>[];

    Future<GitHubYtDlpReleaseSource> source(
      FutureOr<void> Function(HttpRequest request) respond, {
      Duration timeout = const Duration(seconds: 5),
    }) async {
      requested.clear();
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        requested.add(request.uri.path);
        await respond(request);
      });
      addTearDown(() => server.close(force: true));
      return GitHubYtDlpReleaseSource(
        baseUrl: 'http://127.0.0.1:${server.port}/latest/download',
        checksumTimeout: timeout,
        binaryTimeout: timeout,
      );
    }

    test('baixa o checksum e o binário dos endereços da release', () async {
      final release = await source((request) {
        request.response
          ..write('abc')
          ..close();
      });
      final destination = '${directory.path}/yt-dlp.update';

      expect(await release.fetchLatestChecksums(), 'abc');
      await release.downloadLatestBinary(destination);

      expect(File(destination).readAsStringSync(), 'abc');
      expect(requested, [
        '/latest/download/SHA2-256SUMS',
        '/latest/download/yt-dlp',
      ]);
    });

    test('segue o redirecionamento do GitHub', () async {
      final release = await source((request) {
        if (request.uri.path.endsWith('SHA2-256SUMS')) {
          request.response.redirect(Uri.parse('/cdn/sums'));
          return;
        }
        request.response
          ..write('redirecionado')
          ..close();
      });

      expect(await release.fetchLatestChecksums(), 'redirecionado');
    });

    test('quem começa em HTTPS não é levado para HTTP', () {
      Uri uri(String raw) => Uri.parse(raw);
      expect(
        isAllowedReleaseRedirect(uri('https://a/x'), uri('https://b/y')),
        isTrue,
      );
      expect(
        isAllowedReleaseRedirect(uri('https://a/x'), uri('http://b/y')),
        isFalse,
      );
      expect(
        isAllowedReleaseRedirect(uri('http://a/x'), uri('http://a/y')),
        isTrue,
      );
      expect(
        isAllowedReleaseRedirect(uri('http://a/x'), uri('file:///etc/y')),
        isFalse,
      );
    });

    test('redirecionamento para outro esquema é recusado', () async {
      final release = await source((request) {
        request.response
          ..statusCode = 302
          ..headers.set('location', 'ftp://exemplo/sums')
          ..close();
      });

      await expectLater(
        release.fetchLatestChecksums(),
        throwsA(
          isA<ArgyUpdateError>().having(
            (error) => error.message,
            'message',
            contains('inseguro'),
          ),
        ),
      );
    });

    test('redirecionamento sem fim é interrompido', () async {
      final release = await source((request) {
        request.response.redirect(Uri.parse('/de-novo'));
      });

      await expectLater(
        release.fetchLatestChecksums(),
        throwsA(isA<ArgyUpdateError>()),
      );
      expect(requested, hasLength(6));
    });

    test('status diferente de 200 é erro de atualização', () async {
      final release = await source((request) {
        request.response
          ..statusCode = 404
          ..close();
      });

      await expectLater(
        release.fetchLatestChecksums(),
        throwsA(isA<ArgyUpdateError>()),
      );
    });

    test('resposta maior que o limite é interrompida', () async {
      final release = await source((request) {
        request.response
          ..add(List.filled(70 * 1024, 65))
          ..close();
      });

      await expectLater(
        release.fetchLatestChecksums(),
        throwsA(isA<ArgyUpdateError>()),
      );
    });

    test(
      'no prazo, a conexão parada é cortada e nada mais é gravado',
      () async {
        final stalled = Completer<void>();
        final release = await source((request) async {
          request.response
            ..bufferOutput = false
            ..contentLength = 10
            ..write('abc');
          await request.response.flush();
          await stalled.future;
        }, timeout: const Duration(milliseconds: 400));
        addTearDown(stalled.complete);
        final destination = '${directory.path}/yt-dlp.update';

        await expectLater(
          release
              .downloadLatestBinary(destination)
              .timeout(const Duration(seconds: 5)),
          throwsA(isA<ArgyUpdateError>()),
        );

        // O arquivo foi fechado: no Windows, apagar um arquivo aberto falha.
        File(destination).deleteSync();
      },
    );
  });
}
