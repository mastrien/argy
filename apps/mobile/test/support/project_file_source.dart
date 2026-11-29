import 'dart:io';

final RegExp _xmlComment = RegExp(r'<!--[\s\S]*?-->');
final RegExp _blockComment = RegExp(r'/\*[\s\S]*?\*/');
final RegExp _wholeLineSlashComment = RegExp(r'^\s*//.*$', multiLine: true);
final RegExp _trailingSlashComment = RegExp(r'\s//.*$', multiLine: true);
final RegExp _hashComment = RegExp(r'(^|\s)#.*$', multiLine: true);

// Com `core.autocrlf` no Windows o checkout vem em CRLF.
String _readWithUnixLineEndings(String path) =>
    File(path).readAsStringSync().replaceAll('\r\n', '\n');

// Configuração comentada está desativada; as asserções não podem enxergá-la.
String readXmlWithoutComments(String path) =>
    _readWithUnixLineEndings(path).replaceAll(_xmlComment, '');

String readKotlinWithoutComments(String path) => _readWithUnixLineEndings(path)
    .replaceAll(_blockComment, '')
    .replaceAll(_wholeLineSlashComment, '')
    .replaceAll(_trailingSlashComment, '');

String readYamlWithoutComments(String path) =>
    _readWithUnixLineEndings(path).replaceAll(_hashComment, '');

String removeWholeLineDartComments(String source) =>
    source.replaceAll(_wholeLineSlashComment, '');
