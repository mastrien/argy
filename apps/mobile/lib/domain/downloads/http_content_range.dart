final RegExp _contentRange = RegExp(r'^bytes (\d+)-(\d+)/(\d+)$');

/// Lê `Content-Range: bytes início-fim/total` de uma resposta 206. `null` se o
/// cabeçalho não descreve um trecho que vai até o fim do arquivo.
({int start, int total})? parseTailContentRange(String? header) {
  final match = _contentRange.firstMatch(header?.trim() ?? '');
  if (match == null) return null;
  final start = int.parse(match.group(1)!);
  final end = int.parse(match.group(2)!);
  final total = int.parse(match.group(3)!);
  return start <= end && end == total - 1 ? (start: start, total: total) : null;
}
