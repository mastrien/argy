import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../domain/argy_error.dart';
import '../../domain/stats/listening_record.dart';
import '../../domain/sync/sync_library.dart';
import '../../domain/sync/sync_listening_wire.dart';
import '../../domain/sync/sync_wire.dart';
import '../../services/sync/sync_ports.dart';

const int _maxInfoBytes = 64 * 1024;
const int _maxLibraryBytes = 32 * 1024 * 1024;
const String _unreachable =
    'O computador não respondeu. Confira se o Argy está aberto, a '
    'sincronização ligada e os dois na mesma rede.';

final class IoSyncServerClient implements SyncServerClientPort {
  IoSyncServerClient({
    HttpClient? client,
    this.timeout = const Duration(seconds: 8),
  }) : _client = client ?? HttpClient() {
    _client
      ..connectionTimeout = const Duration(seconds: 3)
      // O servidor atende poucas conexões de cada vez.
      ..maxConnectionsPerHost = 4
      // Rede local: um proxy do aparelho não entra no caminho.
      ..findProxy = (_) => 'DIRECT';
  }

  final HttpClient _client;
  final Duration timeout;

  @override
  Future<SyncServerInfo> fetchInfo(Uri server, String token) => _exchange(
    server.replace(path: '/sync/info'),
    token,
    maxBytes: _maxInfoBytes,
    parse: _parseInfo,
  );

  @override
  Future<SyncLibrary> fetchSnapshot(Uri server, String token) => _exchange(
    server.replace(path: '/sync/snapshot'),
    token,
    maxBytes: _maxLibraryBytes,
    parse: (body) => parseSyncLibrary(jsonDecode(body)),
  );

  @override
  Future<List<String>> apply(
    Uri server,
    String token,
    Map<String, Object?> changes,
  ) => _exchange(
    server.replace(path: '/sync/apply'),
    token,
    body: utf8.encode(jsonEncode(changes)),
    maxBytes: _maxLibraryBytes,
    parse: _parseUnknownIds,
  );

  @override
  Future<List<ListeningRecord>> exchangeListening(
    Uri server,
    String token,
    Map<String, Object?> listening,
  ) => _exchange(
    server.replace(path: '/sync/listening'),
    token,
    body: utf8.encode(jsonEncode(listening)),
    maxBytes: _maxLibraryBytes,
    parse: (body) => parseSyncListening(jsonDecode(body)),
  );

  Future<T> _exchange<T>(
    Uri url,
    String token, {
    required int maxBytes,
    required T Function(String body) parse,
    List<int>? body,
  }) async {
    HttpClientRequest? pending;
    try {
      final opening = body == null ? _client.getUrl(url) : _client.postUrl(url);
      final request = await opening.timeout(timeout);
      pending = request;
      // Um redirecionamento levaria o token para outro lugar.
      request.followRedirects = false;
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      if (body != null) {
        // O computador recusa envio sem tamanho declarado.
        request.contentLength = body.length;
        request.add(body);
      }
      // Gravar no banco do outro lado pode demorar mais que responder.
      final response = await request.close().timeout(
        body == null ? timeout : timeout * 4,
      );
      return parse(await _read(response, maxBytes));
    } on IOException {
      throw const ArgyNetworkError(_unreachable);
    } on TimeoutException {
      // Sem isto a conexão ficaria aberta até o outro lado desistir.
      pending?.abort();
      throw const ArgyNetworkError(_unreachable);
    } on FormatException {
      throw const ArgyNetworkError('A resposta não veio de um Argy.');
    }
  }

  Future<String> _read(HttpClientResponse response, int maxBytes) async {
    if (response.statusCode == HttpStatus.unauthorized) {
      await response.drain<void>().timeout(timeout);
      throw const ArgySyncRejectedError(
        'O computador recusou o pareamento. Leia o QR de novo.',
      );
    }
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>().timeout(timeout);
      throw ArgyNetworkError(
        'O computador respondeu com o erro ${response.statusCode}.',
      );
    }
    final bytes = BytesBuilder(copy: false);
    // O prazo vale entre os pedaços: um corpo que para no meio é abandonado.
    await for (final chunk in response.timeout(timeout)) {
      bytes.add(chunk);
      if (bytes.length > maxBytes) {
        throw const FormatException('resposta grande demais');
      }
    }
    return utf8.decode(bytes.takeBytes());
  }

  List<String> _parseUnknownIds(String body) {
    if (jsonDecode(body) case {
      'unknownTrackIds': final List<Object?> unknown,
    }) {
      return [for (final id in unknown) '$id'];
    }
    throw const FormatException('relatório ausente');
  }

  SyncServerInfo _parseInfo(String body) {
    if (jsonDecode(body) case {
      'serverId': final String serverId,
      'name': final String name,
      'protocolVersion': final int protocolVersion,
    }) {
      return SyncServerInfo(
        serverId: serverId,
        name: name,
        protocolVersion: protocolVersion,
      );
    }
    throw const FormatException('campos ausentes');
  }
}
