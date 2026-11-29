import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const int _maxLinesPerSourceFile = 400;

Iterable<File> _dartSources(String directory) => Directory(directory)
    .listSync(recursive: true)
    .whereType<File>()
    .where((file) => file.path.endsWith('.dart'));

List<String> _pathsWhere(
  Iterable<File> files,
  bool Function(File file) violates,
) => [
  for (final file in files)
    if (violates(file)) file.path,
];

void main() {
  final allSources = [..._dartSources('lib'), ..._dartSources('test')];

  test('nenhum arquivo suprime avisos do analyzer', () {
    final suppression = RegExp(r'//\s*ignore(_for_file)?\s*:');

    final offenders = _pathsWhere(
      allSources,
      (file) => suppression.hasMatch(file.readAsStringSync()),
    );

    expect(offenders, isEmpty);
  });

  // O analyzer estrito barra apenas o `dynamic` implícito.
  test('código de produção não usa dynamic explícito', () {
    final explicitDynamic = RegExp(r'\bdynamic\b');

    final offenders = _pathsWhere(
      _dartSources('lib'),
      (file) => explicitDynamic.hasMatch(file.readAsStringSync()),
    );

    expect(offenders, isEmpty);
  });

  test('arquivos respeitam o limite rígido de linhas', () {
    final offenders = _pathsWhere(
      allSources,
      (file) => file.readAsLinesSync().length > _maxLinesPerSourceFile,
    );

    expect(offenders, isEmpty);
  });
}
