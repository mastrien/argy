final class DriveHttpResponse {
  const DriveHttpResponse({
    required this.statusCode,
    required this.body,
    this.contentType = '',
    this.contentDisposition,
    this.contentLength,
    this.contentRange,
  });

  final int statusCode;
  final String contentType;
  final String? contentDisposition;
  final int? contentLength;
  final String? contentRange;
  final Stream<List<int>> body;

  bool get isSuccess => statusCode >= 200 && statusCode < 300;
}

/// Implementações mantêm o cookie jar entre chamadas da mesma instância: o
/// Drive amarra o token de confirmação de vírus aos cookies da primeira
/// resposta.
abstract interface class DriveHttpPort {
  /// `rangeStart` maior que zero pede só o trecho a partir desse byte. Falhas
  /// de rede são lançadas como `ArgyNetworkError`.
  Future<DriveHttpResponse> get(Uri url, {int rangeStart = 0});

  /// Libera o cliente e descarta o cookie jar.
  Future<void> close();
}
