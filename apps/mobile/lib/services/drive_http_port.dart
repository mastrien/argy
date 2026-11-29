final class DriveHttpResponse {
  const DriveHttpResponse({
    required this.statusCode,
    required this.body,
    this.contentType = '',
    this.contentDisposition,
  });

  final int statusCode;
  final String contentType;
  final String? contentDisposition;
  final Stream<List<int>> body;

  bool get isSuccess => statusCode >= 200 && statusCode < 300;
}

/// Implementações mantêm o cookie jar entre chamadas da mesma instância: o
/// Drive amarra o token de confirmação de vírus aos cookies da primeira
/// resposta.
abstract interface class DriveHttpPort {
  Future<DriveHttpResponse> get(Uri url);
}
