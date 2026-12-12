import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../domain/argy_error.dart';
import '../../services/sync/sync_ports.dart';

const int _maxInfoBytes = 64 * 1024;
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
  Future<SyncServerInfo> fetchInfo(Uri server, String token) async {
    HttpClientRequest? pending;
    try {
      final body = await _get(
        server.replace(path: '/sync/info'),
        token,
        (request) => pending = request,
      ).timeout(timeout);
      return _parseInfo(body);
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

  Future<String> _get(
    Uri url,
    String token,
    void Function(HttpClientRequest request) onRequest,
  ) async {
    final request = await _client.getUrl(url);
    onRequest(request);
    // Um redirecionamento levaria o token para outro lugar.
    request.followRedirects = false;
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    final response = await request.close();
    if (response.statusCode == HttpStatus.unauthorized) {
      await response.drain<void>();
      throw const ArgySyncRejectedError(
        'O computador recusou o pareamento. Leia o QR de novo.',
      );
    }
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      throw ArgyNetworkError(
        'O computador respondeu com o erro ${response.statusCode}.',
      );
    }
    final bytes = <int>[];
    await for (final chunk in response) {
      bytes.addAll(chunk);
      if (bytes.length > _maxInfoBytes) {
        throw const FormatException('resposta grande demais');
      }
    }
    return utf8.decode(bytes);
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
