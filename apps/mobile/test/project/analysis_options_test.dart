import 'package:flutter_test/flutter_test.dart';

import '../support/project_file_source.dart';

void main() {
  final options = readYamlWithoutComments('analysis_options.yaml');

  test('modos estritos do analyzer permanecem ligados', () {
    for (final mode in ['casts', 'inference', 'raw-types']) {
      final enabled = RegExp(
        r'^\s+strict-' + mode + r':\s*true\s*$',
        multiLine: true,
      );
      expect(options, matches(enabled), reason: mode);
    }
  });

  // `errors:` e `exclude:` silenciariam avisos sem comentário de supressão.
  test('analyzer não rebaixa diagnósticos nem exclui arquivos', () {
    final silencer = RegExp(r'\b(errors|exclude)\s*:');

    expect(options, isNot(matches(silencer)));
  });
}
