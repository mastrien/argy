import 'package:argy/domain/downloads/http_content_range.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('lê o início e o total de um trecho que vai até o fim', () {
    expect(parseTailContentRange('bytes 5-9/10'), (start: 5, total: 10));
    expect(parseTailContentRange(' bytes 0-0/1 '), (start: 0, total: 1));
  });

  test('recusa trecho incompleto, desconhecido ou malformado', () {
    for (final header in [
      null,
      '',
      'bytes 5-8/10',
      'bytes 5-10/10',
      'bytes 10-9/10',
      'bytes 5-9/*',
      'bytes */10',
      'items 5-9/10',
    ]) {
      expect(parseTailContentRange(header), isNull, reason: '$header');
    }
  });
}
