import 'dart:io';

final RegExp _xmlComment = RegExp(r'<!--[\s\S]*?-->');
final RegExp _blockComment = RegExp(r'/\*[\s\S]*?\*/');
final RegExp _wholeLineSlashComment = RegExp(r'^\s*//.*$', multiLine: true);
final RegExp _trailingSlashComment = RegExp(r'\s//.*$', multiLine: true);
final RegExp _hashComment = RegExp(r'(^|\s)#.*$', multiLine: true);

// Configuração comentada está desativada; as asserções não podem enxergá-la.
String readXmlWithoutComments(String path) =>
    File(path).readAsStringSync().replaceAll(_xmlComment, '');

String readKotlinWithoutComments(String path) => File(path)
    .readAsStringSync()
    .replaceAll(_blockComment, '')
    .replaceAll(_wholeLineSlashComment, '')
    .replaceAll(_trailingSlashComment, '');

String readYamlWithoutComments(String path) =>
    File(path).readAsStringSync().replaceAll(_hashComment, '');

String removeWholeLineDartComments(String source) =>
    source.replaceAll(_wholeLineSlashComment, '');
