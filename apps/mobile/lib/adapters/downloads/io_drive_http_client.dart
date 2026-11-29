import 'dart:io';

import '../../domain/argy_error.dart';
import '../../services/drive_http_port.dart';

const int _maxRedirects = 5;

/// `HttpClient` não guarda cookies; o Drive liga o token de confirmação de
/// vírus aos cookies da primeira resposta, então o jar é mantido aqui, por
/// host (um cookie nunca segue para outro destino de redirecionamento).
final class IoDriveHttpClient implements DriveHttpPort {
  IoDriveHttpClient([HttpClient? client]) : _client = client ?? HttpClient();

  final HttpClient _client;
  final Map<String, Map<String, Cookie>> _cookiesByHost = {};

  @override
  Future<DriveHttpResponse> get(Uri url) async {
    var target = url;
    try {
      for (var hop = 0; hop <= _maxRedirects; hop++) {
        final request = await _client.getUrl(target);
        request.followRedirects = false;
        request.cookies.addAll(_cookiesByHost[target.host]?.values ?? const []);
        final response = await request.close();
        final jar = _cookiesByHost.putIfAbsent(target.host, () => {});
        for (final cookie in response.cookies) {
          jar[cookie.name] = cookie;
        }
        final location = response.headers.value(HttpHeaders.locationHeader);
        if (response.isRedirect && location != null) {
          await response.drain<void>();
          target = target.resolve(location);
          continue;
        }
        return _toResponse(response);
      }
    } on IOException catch (error) {
      throw ArgyNetworkError('Falha ao consultar o Google Drive: $error');
    }
    throw const ArgyNetworkError('Redirecionamentos demais no Google Drive.');
  }

  DriveHttpResponse _toResponse(
    HttpClientResponse response,
  ) => DriveHttpResponse(
    statusCode: response.statusCode,
    contentType: response.headers.value(HttpHeaders.contentTypeHeader) ?? '',
    contentDisposition: response.headers.value('content-disposition'),
    contentLength: response.contentLength >= 0 ? response.contentLength : null,
    body: response,
  );

  @override
  Future<void> close() async {
    _cookiesByHost.clear();
    _client.close(force: true);
  }
}
