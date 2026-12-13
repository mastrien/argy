import 'dart:convert';
import 'dart:io';

import 'package:argy/adapters/sync/io_sync_server_client.dart';
import 'package:argy/domain/argy_error.dart';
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

Future<void> Function(HttpRequest) _reply(int status, String body) =>
    (request) async {
      request.response
        ..statusCode = status
        ..write(body);
      await request.response.close();
    };

const String _info = '{"serverId":"pc-1","name":"PC","protocolVersion":1}';

void main() {
  test('envia o token e lê a identificação do computador', () async {
    final (url, requests) = await _serve(_reply(200, _info));

    final info = await IoSyncServerClient().fetchInfo(url, 'segredo');

    expect((info.serverId, info.name, info.protocolVersion), ('pc-1', 'PC', 1));
    expect(requests.single.uri.path, '/sync/info');
    expect(requests.single.headers.value('authorization'), 'Bearer segredo');
  });

  test('distingue pareamento recusado de computador com problema', () async {
    final (refusing, _) = await _serve(_reply(401, '{}'));
    await expectLater(
      IoSyncServerClient().fetchInfo(refusing, 't'),
      throwsA(isA<ArgySyncRejectedError>()),
    );
    for (final (status, body) in [
      (500, _info),
      (200, 'não é json'),
      (200, '{"name":"PC"}'),
      (200, '$_info${' ' * 70000}'),
    ]) {
      final (url, _) = await _serve(_reply(status, body));
      await expectLater(
        IoSyncServerClient().fetchInfo(url, 't'),
        throwsA(isA<ArgyNetworkError>()),
      );
    }
  });

  test('não leva o token para onde um redirecionamento mandar', () async {
    final (target, reached) = await _serve(_reply(200, _info));
    final (url, _) = await _serve((request) async {
      await request.response.redirect(target.replace(path: '/sync/info'));
    });

    await expectLater(
      IoSyncServerClient().fetchInfo(url, 't'),
      throwsA(isA<ArgyNetworkError>()),
    );
    expect(reached, isEmpty);
  });

  test('computador mudo ou desligado vira erro de rede', () async {
    final (silent, _) = await _serve((request) async {});
    final client = IoSyncServerClient(
      timeout: const Duration(milliseconds: 100),
    );

    for (final url in [silent, Uri.parse('http://127.0.0.1:1')]) {
      await expectLater(
        client.fetchInfo(url, 't'),
        throwsA(isA<ArgyNetworkError>()),
      );
    }
  });

  test('lê a biblioteca e envia mudanças com o tamanho declarado', () async {
    String? received;
    int? length;
    final (url, requests) = await _serve((request) async {
      if (request.method == 'POST') {
        length = request.contentLength;
        received = await utf8.decodeStream(request);
        request.response.write('{"unknownTrackIds":["x"]}');
      } else {
        request.response.write(
          '{"protocolVersion":1,"tracks":[],"playlists":[]}',
        );
      }
      await request.response.close();
    });
    final client = IoSyncServerClient();

    final snapshot = await client.fetchSnapshot(url, 't');
    final unknown = await client.apply(url, 't', {'tracks': <Object>[]});

    expect(snapshot.tracks, isEmpty);
    expect(unknown, ['x']);
    expect(received, '{"tracks":[]}');
    expect(length, 13);
    expect(requests.map((request) => request.uri.path), [
      '/sync/snapshot',
      '/sync/apply',
    ]);
  });

  test('envia as escutas daqui e lê as do computador', () async {
    String? received;
    final (url, requests) = await _serve((request) async {
      received = await utf8.decodeStream(request);
      request.response.write(
        '{"records":[{"day":"2026-12-01","mediaId":"m1","title":"T",'
        '"author":"A","sourceProvider":"youtube","category":"music",'
        '"listenedMs":7}]}',
      );
      await request.response.close();
    });

    final records = await IoSyncServerClient().exchangeListening(url, 't', {
      'deviceId': 'cel',
    });

    expect(requests.single.uri.path, '/sync/listening');
    expect(requests.single.method, 'POST');
    expect(received, '{"deviceId":"cel"}');
    expect((records.single.mediaId, records.single.listenedMs), ('m1', 7));
  });

  test('um corpo que para no meio não prende o cliente', () async {
    final (url, _) = await _serve((request) async {
      request.response
        ..contentLength = 100
        ..write('{');
      await request.response.flush();
    });
    final client = IoSyncServerClient(
      timeout: const Duration(milliseconds: 100),
    );

    // Mais chamadas que o limite de conexões: nenhuma fica presa.
    for (var i = 0; i < 6; i++) {
      await expectLater(
        client.fetchSnapshot(url, 't'),
        throwsA(isA<ArgyNetworkError>()),
      );
    }
  });
}
