import 'dart:convert';
import 'dart:io';

import 'package:argy/adapters/update/github_android_manifest_source.dart';
import 'package:argy/adapters/update/http_apk_downloader.dart';
import 'package:argy/adapters/update/method_channel_apk_installer.dart';
import 'package:argy/adapters/update/sha256_file_checksum.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:argy/services/update_ports.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

late HttpServer _server;
late Future<void> Function(HttpRequest request) _handler;

Uri _url(String path) => Uri.parse('http://127.0.0.1:${_server.port}$path');

Future<void> _json(
  HttpRequest request,
  Object? body, {
  int status = 200,
}) async {
  request.response
    ..statusCode = status
    ..headers.contentType = ContentType.json
    ..write(jsonEncode(body));
  await request.response.close();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() => HttpOverrides.global = null);

  setUp(() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((request) => _handler(request));
  });

  tearDown(() => _server.close(force: true));

  group('GitHubAndroidManifestSource', () {
    test('acha a release mobile mais recente e lê o manifesto', () async {
      final requested = <Uri>[];
      final source = GitHubAndroidManifestSource(
        fetchJson: (url) async {
          requested.add(url);
          if (url.path.endsWith('/latest-android.json')) {
            return {
              'version': '0.2.0',
              'apk_url':
                  'https://github.com/mastrien/argy/releases/download/mobile-v0.2.0/argy.apk',
              'sha256': 'a' * 64,
            };
          }
          return [
            {
              'tag_name': 'v9.9.9',
              'published_at': '2026-12-01T00:00:00Z',
              'assets': <Object?>[],
            },
            {
              'tag_name': 'mobile-v0.2.0',
              'published_at': '2026-11-01T00:00:00Z',
              'assets': [
                {
                  'name': 'latest-android.json',
                  'browser_download_url':
                      'https://github.com/mastrien/argy/releases/download/mobile-v0.2.0/latest-android.json',
                },
              ],
            },
          ];
        },
      );

      final manifest = await source.fetchLatest();

      expect(manifest!.version, '0.2.0');
      expect(
        requested.last.path,
        endsWith('/mobile-v0.2.0/latest-android.json'),
      );
      expect(requested.first.toString(), argyReleasesApiUrl);
    });

    test('manifesto que não é objeto vira ArgyUpdateError', () async {
      final source = GitHubAndroidManifestSource(
        fetchJson: (url) async => url.path.endsWith('.json')
            ? ['não é objeto']
            : [
                {
                  'tag_name': 'mobile-v0.2.0',
                  'assets': [
                    {
                      'name': 'latest-android.json',
                      'browser_download_url': 'https://x/latest-android.json',
                    },
                  ],
                },
              ],
      );

      await expectLater(source.fetchLatest(), throwsA(isA<ArgyUpdateError>()));
    });

    test('sem release mobile devolve null', () async {
      _handler = (request) => _json(request, [
        {'tag_name': 'v1.0.0', 'assets': <Object?>[]},
      ]);

      final latest = await GitHubAndroidManifestSource(
        releasesUrl: _url('/releases'),
      ).fetchLatest();

      expect(latest, isNull);
    });

    test('HTTP de erro e JSON inválido viram ArgyUpdateError', () async {
      _handler = (request) =>
          _json(request, {'message': 'rate limit'}, status: 403);
      await expectLater(
        GitHubAndroidManifestSource(
          releasesUrl: _url('/releases'),
        ).fetchLatest(),
        throwsA(
          isA<ArgyUpdateError>().having(
            (e) => e.message,
            'message',
            contains('403'),
          ),
        ),
      );

      _handler = (request) async {
        request.response.write('<html>não é json');
        await request.response.close();
      };
      await expectLater(
        GitHubAndroidManifestSource(
          releasesUrl: _url('/releases'),
        ).fetchLatest(),
        throwsA(isA<ArgyUpdateError>()),
      );
    });

    test('servidor inalcançável vira ArgyUpdateError', () async {
      final url = _url('/releases');
      await _server.close(force: true);

      await expectLater(
        GitHubAndroidManifestSource(releasesUrl: url).fetchLatest(),
        throwsA(isA<ArgyUpdateError>()),
      );
      _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    });
  });

  group('HttpApkDownloader', () {
    late Directory directory;

    setUp(() => directory = Directory.systemTemp.createTempSync('argy-apk-'));
    tearDown(() => directory.deleteSync(recursive: true));

    test('baixa com progresso e grava o arquivo', () async {
      final body = List<int>.generate(5000, (i) => i % 251);
      _handler = (request) async {
        request.response
          ..contentLength = body.length
          ..add(body);
        await request.response.close();
      };
      final seen = <(int, int?)>[];

      final path = await HttpApkDownloader(directoryPath: directory.path)
          .download(
            _url('/argy.apk'),
            onProgress: (downloaded, total) => seen.add((downloaded, total)),
          );

      expect(File(path).readAsBytesSync(), body);
      expect(seen.last, (5000, 5000));
      expect(seen.every((entry) => entry.$2 == 5000), isTrue);
    });

    test('corpo truncado vira ArgyUpdateError e não deixa arquivo', () async {
      _handler = (request) async {
        final socket = await request.response.detachSocket();
        socket.write(
          'HTTP/1.1 200 OK\r\ncontent-length: 100\r\n\r\n0123456789',
        );
        await socket.flush();
        socket.destroy();
      };
      final downloader = HttpApkDownloader(directoryPath: directory.path);

      await expectLater(
        downloader.download(_url('/x.apk'), onProgress: (_, _) {}),
        throwsA(isA<ArgyUpdateError>()),
      );
      expect(File('${directory.path}/argy-update.apk').existsSync(), isFalse);
    });

    test('HTTP de erro vira ArgyUpdateError sem deixar arquivo', () async {
      _handler = (request) async {
        request.response.statusCode = 404;
        await request.response.close();
      };
      final downloader = HttpApkDownloader(directoryPath: directory.path);

      await expectLater(
        downloader.download(_url('/x.apk'), onProgress: (_, _) {}),
        throwsA(isA<ArgyUpdateError>()),
      );
      expect(File('${directory.path}/argy-update.apk').existsSync(), isFalse);
    });

    test('redirecionamento para HTTP é recusado', () async {
      _handler = (request) async {
        request.response
          ..statusCode = HttpStatus.found
          ..headers.set('location', 'http://127.0.0.1:1/outro.apk');
        await request.response.close();
      };

      await expectLater(
        HttpApkDownloader(
          directoryPath: directory.path,
        ).download(_url('/x.apk'), onProgress: (_, _) {}),
        throwsA(
          isA<ArgyUpdateError>().having(
            (e) => e.message,
            'message',
            contains('HTTPS'),
          ),
        ),
      );
    });

    test('delete remove o arquivo e tolera arquivo ausente', () async {
      final file = File('${directory.path}/a.apk')..writeAsBytesSync([1]);
      final downloader = HttpApkDownloader(directoryPath: directory.path);

      await downloader.delete(file.path);
      await downloader.delete(file.path);

      expect(file.existsSync(), isFalse);
    });
  });

  group('Sha256FileChecksum', () {
    test(
      'calcula o SHA-256 conhecido de "abc" e falha para arquivo ausente',
      () async {
        final directory = Directory.systemTemp.createTempSync('argy-sha-');
        addTearDown(() => directory.deleteSync(recursive: true));
        final file = File('${directory.path}/abc.bin')
          ..writeAsStringSync('abc');

        expect(
          await const Sha256FileChecksum().sha256Of(file.path),
          'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
        );
        await expectLater(
          const Sha256FileChecksum().sha256Of('${directory.path}/nada'),
          throwsA(isA<ArgyUpdateError>()),
        );
      },
    );
  });

  group('MethodChannelApkInstaller', () {
    const channel = MethodChannel(apkInstallerChannelName);
    final calls = <MethodCall>[];

    void mock(Future<Object?> Function(MethodCall call) handler) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) {
            calls.add(call);
            return handler(call);
          });
    }

    tearDown(() {
      calls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test(
      'permissão concedida, negada e instalação enviam o contrato certo',
      () async {
        mock(
          (call) async =>
              call.method == 'canRequestPackageInstalls' ? true : null,
        );
        final installer = MethodChannelApkInstaller();
        expect(
          await installer.checkInstallPermission(),
          ApkInstallPermission.granted,
        );

        mock(
          (call) async =>
              call.method == 'canRequestPackageInstalls' ? false : null,
        );
        expect(
          await installer.checkInstallPermission(),
          ApkInstallPermission.needsUserAuthorization,
        );

        await installer.openInstallPermissionSettings();
        await installer.install('/cache/a.apk');

        expect(calls.map((call) => call.method), [
          'canRequestPackageInstalls',
          'canRequestPackageInstalls',
          'openInstallPermissionSettings',
          'installApk',
        ]);
        expect(
          (calls.last.arguments as Map<Object?, Object?>)['path'],
          '/cache/a.apk',
        );
      },
    );

    test('falha nativa e ausência do plugin viram ArgyUpdateError', () async {
      mock(
        (_) async => throw PlatformException(code: 'x', message: 'recusado'),
      );
      await expectLater(
        MethodChannelApkInstaller().install('/a.apk'),
        throwsA(isA<ArgyUpdateError>()),
      );

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      await expectLater(
        MethodChannelApkInstaller().install('/a.apk'),
        throwsA(isA<ArgyUpdateError>()),
      );
    });
  });
}
