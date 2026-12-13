import 'dart:async';
import 'dart:io';

import '../../domain/argy_error.dart';
import '../../services/sync/sync_media_ports.dart';

/// Um podcast longo fica bem abaixo disto; acima, o outro lado está errado.
const int _maxMediaBytes = 4 * 1024 * 1024 * 1024;
const String _interrupted =
    'O download do computador não terminou. Confira se o Argy continua aberto '
    'e os dois na mesma rede.';

final class IoSyncMediaClient implements SyncMediaClientPort {
  IoSyncMediaClient({
    HttpClient? client,
    this.timeout = const Duration(seconds: 15),
  }) : _client = client ?? HttpClient() {
    _client
      ..connectionTimeout = const Duration(seconds: 3)
      ..maxConnectionsPerHost = 2
      ..findProxy = (_) => 'DIRECT';
  }

  final HttpClient _client;
  final Duration timeout;

  @override
  Future<String> download(
    Uri server,
    String token, {
    required String trackId,
    required SyncMediaKind kind,
    required String targetPath,
    TransferProgress? onProgress,
  }) async {
    HttpClientRequest? pending;
    try {
      final url = server.replace(
        pathSegments: ['sync', 'media', trackId, kind.name],
      );
      final request = await _client.getUrl(url).timeout(timeout);
      pending = request;
      // Um redirecionamento levaria o token para outro lugar.
      request.followRedirects = false;
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final response = await request.close().timeout(timeout);
      await _check(response);
      await _save(response, targetPath, onProgress);
      return response.headers.contentType?.mimeType ?? '';
    } on FileSystemException catch (error) {
      pending?.abort();
      throw ArgyPersistenceError('Falha ao gravar o arquivo: $error');
    } on IOException {
      throw const ArgyNetworkError(_interrupted);
    } on TimeoutException {
      pending?.abort();
      throw const ArgyNetworkError(_interrupted);
    }
  }

  Future<void> _check(HttpClientResponse response) async {
    if (response.statusCode == HttpStatus.ok) {
      final length = response.contentLength;
      if (length >= 0 && length <= _maxMediaBytes) return;
    }
    await response.drain<void>().timeout(timeout);
    throw switch (response.statusCode) {
      HttpStatus.unauthorized => const ArgySyncRejectedError(
        'O computador recusou o pareamento. Leia o QR de novo.',
      ),
      HttpStatus.notFound => const ArgyNotFoundError(
        'O computador não tem mais este arquivo.',
      ),
      final status => ArgyNetworkError(
        'O computador respondeu com o erro $status.',
      ),
    };
  }

  // Sem `IOSink`: nele o erro de escrita escapa sem tratamento.
  Future<void> _save(
    HttpClientResponse response,
    String targetPath,
    TransferProgress? onProgress,
  ) async {
    final total = response.contentLength;
    final file = File(targetPath);
    await file.parent.create(recursive: true);
    final output = await file.open(mode: FileMode.write);
    var received = 0;
    try {
      // O prazo vale entre os pedaços, não para o arquivo inteiro.
      await for (final chunk in response.timeout(timeout)) {
        await output.writeFrom(chunk);
        received += chunk.length;
        onProgress?.call(received, total);
      }
      await output.flush();
    } finally {
      await output.close();
    }
    if (received != total) throw const ArgyNetworkError(_interrupted);
  }
}
