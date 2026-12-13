import 'dart:io';

import 'package:argy/adapters/sync/io_sync_media_client.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:argy/services/sync/sync_media_ports.dart';
import 'package:flutter_test/flutter_test.dart';

Future<(Uri, List<HttpRequest>)> _serve(
  Future<void> Function(HttpRequest request) answer,
) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  final requests = <HttpRequest>[];
  server.listen((request) async {
    requests.add(request);
    await answer(request);
  });
  return (Uri.parse('http://127.0.0.1:${server.port}'), requests);
}

void main() {
  late Directory folder;

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('argy_media_client');
    addTearDown(() => folder.delete(recursive: true));
  });

  Future<String> fetch(Uri url, {TransferProgress? onProgress}) =>
      IoSyncMediaClient(timeout: const Duration(milliseconds: 300)).download(
        url,
        'segredo',
        trackId: 'media-1',
        kind: SyncMediaKind.cover,
        targetPath: '${folder.path}/novo/capa',
        onProgress: onProgress,
      );

  test('grava o arquivo e devolve o tipo', () async {
    final (url, requests) = await _serve((request) async {
      request.response
        ..headers.contentType = ContentType('image', 'png')
        ..contentLength = 3
        ..add([1, 2, 3]);
      await request.response.close();
    });
    var last = (0, 0);

    final type = await fetch(url, onProgress: (a, b) => last = (a, b));

    expect(type, 'image/png');
    expect(await File('${folder.path}/novo/capa').readAsBytes(), [1, 2, 3]);
    expect(last, (3, 3));
    expect(requests.single.uri.path, '/sync/media/media-1/cover');
    expect(requests.single.headers.value('authorization'), 'Bearer segredo');
  });

  test('cada recusa vira o seu erro', () async {
    for (final (status, matcher) in [
      (401, isA<ArgySyncRejectedError>()),
      (404, isA<ArgyNotFoundError>()),
      (500, isA<ArgyNetworkError>()),
    ]) {
      final (url, _) = await _serve((request) async {
        request.response.statusCode = status;
        await request.response.close();
      });

      await expectLater(fetch(url), throwsA(matcher));
    }
  });

  test('corpo que para no meio não passa por inteiro', () async {
    final (url, _) = await _serve((request) async {
      request.response
        ..contentLength = 10
        ..add([1, 2]);
      await request.response.flush();
    });

    await expectLater(fetch(url), throwsA(isA<ArgyNetworkError>()));
  });

  test('sem tamanho declarado não se aceita', () async {
    final (url, _) = await _serve((request) async {
      request.response
        ..contentLength = -1
        ..add([1, 2]);
      await request.response.close();
    });

    await expectLater(fetch(url), throwsA(isA<ArgyNetworkError>()));
  });

  test('não leva o token para onde um redirecionamento mandar', () async {
    final (target, reached) = await _serve((request) async {
      request.response
        ..contentLength = 1
        ..add([1]);
      await request.response.close();
    });
    final (url, _) = await _serve((request) async {
      await request.response.redirect(target.replace(path: '/x'));
    });

    await expectLater(fetch(url), throwsA(isA<ArgyNetworkError>()));

    expect(reached, isEmpty);
  });

  test('falha de disco é de persistência', () async {
    await File('${folder.path}/novo').writeAsString('é um arquivo');
    final (url, _) = await _serve((request) async {
      request.response
        ..contentLength = 1
        ..add([1]);
      await request.response.close();
    });

    await expectLater(fetch(url), throwsA(isA<ArgyPersistenceError>()));
  });
}
