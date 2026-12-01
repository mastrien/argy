import 'dart:async';
import 'dart:io';

import '../../domain/argy_error.dart';
import '../../services/drive_http_port.dart';
import 'drive_cookie_jar.dart';

const int _maxRedirects = 5;
const Duration _defaultResponseTimeout = Duration(seconds: 60);

/// `HttpClient` não guarda cookies; o Drive liga o token de confirmação de
/// vírus aos cookies da primeira resposta, então o jar é mantido aqui, com
/// escopo de domínio.
final class IoDriveHttpClient implements DriveHttpPort {
  IoDriveHttpClient([
    HttpClient? client,
    this._responseTimeout = _defaultResponseTimeout,
  ]) : _client = (client ?? HttpClient())
         ..connectionTimeout = const Duration(seconds: 30);

  final HttpClient _client;
  final Duration _responseTimeout;
  final DriveCookieJar _jar = DriveCookieJar();

  @override
  Future<DriveHttpResponse> get(Uri url, {int rangeStart = 0}) async {
    var target = url;
    try {
      for (var hop = 0; hop <= _maxRedirects; hop++) {
        final request = await _client.getUrl(target);
        request.followRedirects = false;
        request.cookies.addAll(_jar.cookiesFor(target.host));
        _askForRawBytes(request, rangeStart);
        final response = await request.close().timeout(
          _responseTimeout,
          onTimeout: () {
            request.abort();
            throw TimeoutException('sem resposta');
          },
        );
        for (final cookie in response.cookies) {
          _jar.store(target.host, cookie);
        }
        final location = response.headers.value(HttpHeaders.locationHeader);
        if (response.isRedirect && location != null) {
          await response.drain<void>().timeout(_responseTimeout);
          target = target.resolve(location);
          continue;
        }
        return _toResponse(response);
      }
    } on IOException catch (error) {
      throw ArgyNetworkError('Falha ao consultar o Google Drive: $error');
    } on TimeoutException {
      throw const ArgyNetworkError('O Google Drive não respondeu a tempo.');
    }
    throw const ArgyNetworkError('Redirecionamentos demais no Google Drive.');
  }

  // Tamanhos e posições do Range valem para os bytes do arquivo, não para um
  // gzip dele: a compressão é recusada já na primeira requisição.
  void _askForRawBytes(HttpClientRequest request, int start) {
    request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
    if (start > 0) {
      request.headers.set(HttpHeaders.rangeHeader, 'bytes=$start-');
    }
  }

  DriveHttpResponse _toResponse(
    HttpClientResponse response,
  ) => DriveHttpResponse(
    statusCode: response.statusCode,
    contentType: response.headers.value(HttpHeaders.contentTypeHeader) ?? '',
    contentDisposition: response.headers.value('content-disposition'),
    contentLength: response.contentLength >= 0 ? response.contentLength : null,
    contentRange: response.headers.value(HttpHeaders.contentRangeHeader),
    body: response,
  );

  @override
  Future<void> close() async {
    _jar.clear();
    _client.close(force: true);
  }
}
