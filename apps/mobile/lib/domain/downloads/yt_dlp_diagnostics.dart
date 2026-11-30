const int _maxDiagnosticLines = 20;
const int _maxLineLength = 300;

final RegExp _longUrl = RegExp(r'(https?://[^/\s"]+)/[^\s"]{25,}');
final RegExp _relevantLine = RegExp(
  r'^(\[debug\] (yt-dlp version|JS runtimes)|WARNING:|ERROR:)',
);
// Parâmetros que identificam o aparelho ou autorizam o acesso à mídia.
final RegExp _sensitiveParameter = RegExp(
  r'([?&;/](?:ip|sig|signature|lsig|token|key|pot|expire|ei|n)[=/])[^&;/\s"\x27]+',
  caseSensitive: false,
);
// "No remote IPv4 addresses" é como o yt-dlp diz que `--force-ipv4` não deixou
// endereço algum. Falha de DNS fica de fora: sem rede ela também acontece, e
// largar o IPv4 volta ao caminho lento.
final RegExp _unreachableNetwork = RegExp(
  'Network is unreachable|No route to host|Cannot assign requested address|'
  'Address family for hostname not supported|No remote IPv4 addresses|'
  r'\[Errno (99|101|113)\]',
  caseSensitive: false,
);

/// A saída de erro do yt-dlp reduzida ao que cabe na tela e no histórico.
final class YtDlpFailureReport {
  const YtDlpFailureReport({required this.summary, required this.details});

  final String summary;
  final List<String> details;
}

// Endereços de mídia carregam tokens e IP do aparelho.
String _redact(String line) {
  final redacted = line
      .replaceAllMapped(_longUrl, (match) => '${match.group(1)}/…')
      .replaceAllMapped(_sensitiveParameter, (match) => '${match.group(1)}…');
  return redacted.length <= _maxLineLength
      ? redacted
      : '${redacted.substring(0, _maxLineLength)}…';
}

List<String> _nonBlankLines(String output) => [
  for (final line in output.split('\n'))
    if (line.trim().isNotEmpty) line.trim(),
];

String? _lastErrorLine(List<String> lines) {
  for (final line in lines.reversed) {
    if (line.startsWith('ERROR:')) return line;
  }
  return null;
}

YtDlpFailureReport summarizeYtDlpFailure(String errorOutput) {
  final lines = _nonBlankLines(errorOutput);
  final relevant = lines.where(_relevantLine.hasMatch).map(_redact).toList();
  final summary =
      _lastErrorLine(lines) ?? lines.lastOrNull ?? 'erro sem mensagem';
  // As últimas linhas são as mais próximas da falha.
  final skipped = relevant.length - _maxDiagnosticLines;
  return YtDlpFailureReport(
    summary: _redact(summary),
    details: skipped > 0
        ? [relevant.first, ...relevant.sublist(skipped + 1)]
        : relevant,
  );
}

/// Falhas em que insistir só no IPv4 pode ser a própria causa. Só o erro final
/// conta: avisos de tentativas que o yt-dlp já superou não explicam a falha.
bool isUnreachableNetworkFailure(String errorOutput) {
  final error = _lastErrorLine(_nonBlankLines(errorOutput));
  return error != null && _unreachableNetwork.hasMatch(error);
}
