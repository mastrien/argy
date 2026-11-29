import 'dart:io';

import '../../domain/argy_error.dart';
import '../../services/drive_http_port.dart';

const int _maxRedirects = 5;

/// `HttpClient` não guarda cookies; o Drive liga o token de confirmação de
/// vírus aos cookies da primeira resposta, então o jar é mantido aqui.
final class IoDriveHttpClient implements DriveHttpPort {
  IoDriveHttpClient([HttpClient? client]) : _client = client ?? HttpClient();

  final HttpClient _client;
  final Map<String, Cookie> _cookies = {};

  @override
  Future<DriveHttpResponse> get(Uri url) async {
    var target = url;
    try {
      for (var hop = 0; hop <= _maxRedirects; hop++) {
        final request = await _client.getUrl(target);
        request.followRedirects = false;
        if (_cookies.isNotEmpty) request.cookies.addAll(_cookies.values);
        final response = await request.close();
        for (final cookie in response.cookies) {
          _cookies[cookie.name] = cookie;
        }
        final location = response.headers.value(HttpHeaders.locationHeader);
        if (response.isRedirect && location != null) {
          await response.drain<void>();
          target = target.resolve(location);
          continue;
        }
        return DriveHttpResponse(
          statusCode: response.statusCode,
          contentType:
              response.headers.value(HttpHeaders.contentTypeHeader) ?? '',
          contentDisposition: response.headers.value('content-disposition'),
          body: response,
        );
      }
    } on IOException catch (error) {
      throw ArgyNetworkError('Falha ao consultar o Google Drive: $error');
    }
    throw const ArgyNetworkError('Redirecionamentos demais no Google Drive.');
  }
}
