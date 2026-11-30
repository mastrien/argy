const int _maxDiagnosticLines = 20;
const int _maxLineLength = 300;

final RegExp _longUrl = RegExp(r'(https?://[^/\s"]+)/[^\s"]{25,}');
final RegExp _relevantLine = RegExp(
  r'^(\[debug\] (yt-dlp version|JS runtimes)|WARNING:|ERROR:)',
);
final RegExp _unreachableNetwork = RegExp(
  'Network is unreachable|No route to host|Cannot assign requested address|'
  'Address family for hostname not supported|'
  r'No address associated with hostname|\[Errno (99|101|113)\]',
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
  final redacted = line.replaceAllMapped(
    _longUrl,
    (match) => '${match.group(1)}/…',
  );
  return redacted.length <= _maxLineLength
      ? redacted
      : '${redacted.substring(0, _maxLineLength)}…';
}

YtDlpFailureReport summarizeYtDlpFailure(String errorOutput) {
  final lines = [
    for (final line in errorOutput.split('\n'))
      if (line.trim().isNotEmpty) line.trim(),
  ];
  final relevant = lines.where(_relevantLine.hasMatch).map(_redact).toList();
  final errors = lines.where((line) => line.startsWith('ERROR:'));
  final summary = errors.isNotEmpty
      ? errors.last
      : lines.isNotEmpty
      ? lines.last
      : 'erro sem mensagem';
  // As últimas linhas são as mais próximas da falha.
  final skipped = relevant.length - _maxDiagnosticLines;
  return YtDlpFailureReport(
    summary: _redact(summary),
    details: skipped > 0
        ? [relevant.first, ...relevant.sublist(skipped + 1)]
        : relevant,
  );
}

/// Falhas em que insistir só no IPv4 pode ser a própria causa.
bool isUnreachableNetworkFailure(String errorOutput) =>
    _unreachableNetwork.hasMatch(errorOutput);
