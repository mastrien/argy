import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:argy/adapters/downloads/io_drive_http_client.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:argy/services/download_cancel_token.dart';
import 'package:argy/services/google_drive_fetch_outcome.dart';
import 'package:argy/services/google_drive_video_fetcher.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_drive_http.dart';
import '../../support/in_memory_download_workspace.dart';

late HttpServer _server;
late List<HttpRequest> _seen;
late Future<void> Function(HttpRequest request) _handler;

Uri _url(String path) => Uri.parse('http://127.0.0.1:${_server.port}$path');

void main() {
  setUp(() async {
    _seen = [];
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((request) async {
      _seen.add(request);
      await _handler(request);
    });
  });

  tearDown(() => _server.close(force: true));

  test('lê status, tipo, nome do arquivo e corpo', () async {
    _handler = (request) async {
      request.response
        ..headers.contentType = ContentType('video', 'mp4')
        ..headers.set('content-disposition', 'attachment; filename="a.mp4"')
        ..add([1, 2, 3]);
      await request.response.close();
    };

    final response = await IoDriveHttpClient().get(_url('/uc'));

    expect(response.statusCode, 200);
    expect(response.contentType, startsWith('video/mp4'));
    expect(response.contentDisposition, contains('a.mp4'));
    expect(await response.body.expand((chunk) => chunk).toList(), [1, 2, 3]);
  });

  test(
    'segue redirecionamentos e reenvia os cookies da primeira resposta',
    () async {
      _handler = (request) async {
        if (request.uri.path == '/uc') {
          request.response
            ..headers.add('set-cookie', 'download_warning=tok; Path=/')
            ..statusCode = HttpStatus.found
            ..headers.set('location', '/final');
        } else {
          request.response
            ..headers.contentType = ContentType.text
            ..write(
              request.cookies.map((c) => '${c.name}=${c.value}').join(','),
            );
        }
        await request.response.close();
      };

      final response = await IoDriveHttpClient().get(_url('/uc'));

      expect(await utf8.decodeStream(response.body), 'download_warning=tok');
      expect(_seen.map((r) => r.uri.path), ['/uc', '/final']);
    },
  );

  test('laço de redirecionamentos vira ArgyNetworkError', () async {
    _handler = (request) async {
      request.response
        ..statusCode = HttpStatus.found
        ..headers.set('location', '/uc');
      await request.response.close();
    };

    await expectLater(
      IoDriveHttpClient().get(_url('/uc')),
      throwsA(isA<ArgyNetworkError>()),
    );
  });

  test('servidor inalcançável vira ArgyNetworkError', () async {
    final port = _server.port;
    await _server.close(force: true);

    await expectLater(
      IoDriveHttpClient().get(Uri.parse('http://127.0.0.1:$port/uc')),
      throwsA(isA<ArgyNetworkError>()),
    );
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  });

  test('pede o trecho sem compressão e lê o Content-Range', () async {
    final asked = <(String?, String?)>[];
    _handler = (request) async {
      asked.add((
        request.headers.value('range'),
        request.headers.value('accept-encoding'),
      ));
      if (request.uri.path == '/uc') {
        request.response
          ..statusCode = HttpStatus.found
          ..headers.set('location', '/final');
      } else {
        request.response
          ..statusCode = HttpStatus.partialContent
          ..headers.set('content-range', 'bytes 5-6/7')
          ..add([5, 6]);
      }
      await request.response.close();
    };
    final client = IoDriveHttpClient();

    final response = await client.get(_url('/uc'), rangeStart: 5);

    expect(response.statusCode, 206);
    expect(response.contentRange, 'bytes 5-6/7');
    expect(await response.body.expand((chunk) => chunk).toList(), [5, 6]);
    expect(asked, [('bytes=5-', 'identity'), ('bytes=5-', 'identity')]);

    asked.clear();
    await (await client.get(_url('/final'))).body.drain<void>();
    // Sem Range, mas ainda sem compressão: o tamanho tem de ser o do arquivo.
    expect(asked, [(null, 'identity')]);
  });

  test('servidor que não responde estoura o prazo como erro de rede', () async {
    final release = Completer<void>();
    addTearDown(release.complete);
    _handler = (request) => release.future;

    await expectLater(
      IoDriveHttpClient(
        null,
        const Duration(milliseconds: 100),
      ).get(_url('/uc')),
      throwsA(isA<ArgyNetworkError>()),
    );
  });

  test('corpo de redirecionamento parado estoura o prazo', () async {
    _handler = (request) async {
      request.response
        ..statusCode = HttpStatus.found
        ..headers.set('location', '/final')
        ..contentLength = 10;
      final socket = await request.response.detachSocket();
      addTearDown(socket.destroy);
      await socket.flush();
    };

    await expectLater(
      IoDriveHttpClient(
        null,
        const Duration(milliseconds: 200),
      ).get(_url('/uc')).timeout(const Duration(seconds: 5)),
      throwsA(isA<ArgyNetworkError>()),
    );
  });

  test('queda real no meio do corpo é retomada com Range', () async {
    const total = 20;
    final whole = [...mp4Header, 1, 2, 3, 4, 5, 6, 7, 8];
    _handler = (request) async {
      final range = request.headers.value('range');
      if (range == null) {
        // Promete 20 bytes, entrega 14 e derruba a conexão.
        request.response
          ..headers.contentType = ContentType('video', 'mp4')
          ..contentLength = total;
        final socket = await request.response.detachSocket();
        socket.add(whole.sublist(0, 14));
        await socket.flush();
        socket.destroy();
        return;
      }
      final from = int.parse(range.substring('bytes='.length).split('-').first);
      request.response
        ..statusCode = HttpStatus.partialContent
        ..headers.contentType = ContentType('video', 'mp4')
        ..headers.set('content-range', 'bytes $from-${total - 1}/$total')
        ..add(whole.sublist(from));
      await request.response.close();
    };
    final workspace = InMemoryDownloadWorkspace();

    final outcome =
        await GoogleDriveVideoFetcher(
          IoDriveHttpClient.new,
          workspace,
          wait: (_) async {},
        ).fetch(
          _url('/uc?export=download&id=F'),
          '/staging/j/v.mp4',
          cancelToken: DownloadCancelToken(),
          onProgress: (_) {},
        );

    expect((outcome as GoogleDriveVideoDownloaded).bytesWritten, total);
    expect(workspace.files['/staging/j/v.mp4'], whole);
    expect(_seen.length, greaterThan(1));
  });

  test('o fluxo completo do Drive contra um servidor HTTP real', () async {
    _handler = (request) async {
      if (request.uri.queryParameters.containsKey('confirm')) {
        request.response
          ..headers.contentType = ContentType('application', 'octet-stream')
          ..add(mp4Header)
          ..add([5, 6]);
      } else {
        request.response
          ..headers.contentType = ContentType.html
          ..write(
            '<form action="/uc"><input name="id" value="F"><input name="confirm" value="t"></form>',
          );
      }
      await request.response.close();
    };
    final workspace = InMemoryDownloadWorkspace();

    final outcome =
        await GoogleDriveVideoFetcher(IoDriveHttpClient.new, workspace).fetch(
          _url('/uc?export=download&id=F'),
          '/staging/j/v.mp4',
          cancelToken: DownloadCancelToken(),
          onProgress: (_) {},
        );

    expect((outcome as GoogleDriveVideoDownloaded).confirmedVirusScan, isTrue);
    expect(workspace.files['/staging/j/v.mp4'], [...mp4Header, 5, 6]);
    expect(_seen, hasLength(2));
  });

  test(
    'cookie de um host não segue para outro destino de redirecionamento',
    () async {
      final redirectedCookies = <String>[];
      _handler = (request) async {
        if (request.uri.path == '/uc') {
          request.response
            ..headers.add('set-cookie', 'download_warning=tok; Path=/')
            ..statusCode = HttpStatus.found
            ..headers.set('location', 'http://localhost:${_server.port}/final');
        } else {
          redirectedCookies.addAll(request.cookies.map((c) => c.name));
          request.response.headers.contentType = ContentType.text;
        }
        await request.response.close();
      };

      await IoDriveHttpClient().get(_url('/uc'));

      expect(_seen.map((r) => r.uri.path), ['/uc', '/final']);
      expect(redirectedCookies, isEmpty);
    },
  );

  test('close descarta o jar e o cliente deixa de aceitar chamadas', () async {
    _handler = (request) async {
      request.response.headers.add('set-cookie', 'a=b; Path=/');
      await request.response.close();
    };
    final client = IoDriveHttpClient();
    final response = await client.get(_url('/uc'));
    await response.body.drain<void>();

    await client.close();

    await expectLater(client.get(_url('/uc')), throwsA(anything));
  });

  test(
    'contentLength vem do cabeçalho e fica nulo quando o servidor não informa',
    () async {
      _handler = (request) async {
        if (request.uri.path == '/sized') {
          request.response
            ..contentLength = 3
            ..add([1, 2, 3]);
        } else {
          request.response
            ..headers.chunkedTransferEncoding = true
            ..add([1, 2, 3]);
        }
        await request.response.close();
      };
      final client = IoDriveHttpClient();

      final sized = await client.get(_url('/sized'));
      await sized.body.drain<void>();
      final chunked = await client.get(_url('/chunked'));
      await chunked.body.drain<void>();

      expect(sized.contentLength, 3);
      expect(chunked.contentLength, isNull);
    },
  );
}
