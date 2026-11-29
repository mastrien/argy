import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../support/project_file_source.dart';

const int _maxLinesPerSourceFile = 400;
// Este arquivo cita a palavra proibida na própria regra.
const String _policyTestName = 'source_policy_test.dart';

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
  test('código Dart não usa dynamic explícito', () {
    final explicitDynamic = RegExp(r'\bdynamic\b');

    final offenders = _pathsWhere(
      allSources.where((file) => !file.path.endsWith(_policyTestName)),
      (file) => explicitDynamic.hasMatch(
        removeWholeLineDartComments(file.readAsStringSync()),
      ),
    );

    expect(offenders, isEmpty);
  });

  test('a interface não usa emojis', () {
    final emoji = RegExp(
      r'[\u{1F000}-\u{1FAFF}\u{2300}-\u{23FF}\u{2600}-\u{27BF}\u{2B00}-\u{2BFF}\u{FE0F}]',
      unicode: true,
    );

    final offenders = _pathsWhere(
      _dartSources('lib'),
      (file) => emoji.hasMatch(file.readAsStringSync()),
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
