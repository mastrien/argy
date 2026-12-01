import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:flutter_test/flutter_test.dart';

late Directory _dir;

String packageTestPath(String name) => '${_dir.path}/$name';

/// Pasta temporária por teste. No Windows, o isolate encerrado solta os
/// arquivos com algum atraso, então a limpeza tenta de novo.
void useTempPackageDirectory() {
  setUp(() => _dir = Directory.systemTemp.createTempSync('argy-zip-'));
  tearDown(() async {
    for (var attempt = 0; ; attempt++) {
      try {
        _dir.deleteSync(recursive: true);
        return;
      } on FileSystemException {
        if (attempt == 10) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
    }
  });
}

List<int> sampleBytes(int length, int seed) => [
  for (var i = 0; i < length; i++) (i * 7 + seed) % 251,
];

Future<String> writeSourceFile(String name, List<int> bytes) async {
  final file = File(packageTestPath(name));
  await file.writeAsBytes(bytes);
  return file.path;
}

/// Zip montado à mão, para os casos que o app nunca grava.
String zipOf(Map<String, List<int>> entries, {String name = 'feito.zip'}) {
  final path = packageTestPath(name);
  final encoder = ZipFileEncoder()..create(path, level: ZipFileEncoder.store);
  entries.forEach((entry, bytes) {
    encoder.addArchiveFile(ArchiveFile.bytes(entry, bytes));
  });
  encoder.closeSync();
  return path;
}

List<int> manifestBytes(Map<String, Object?> json) =>
    utf8.encode(jsonEncode(json));

Future<void> expectInvalid(Future<Object?> action, [Object? message]) =>
    expectLater(
      action,
      throwsA(
        isA<ArgyInvalidInputError>().having(
          (error) => error.message,
          'message',
          message ?? isNotEmpty,
        ),
      ),
    );

int indexOfBytes(List<int> haystack, List<int> needle) {
  for (var i = 0; i <= haystack.length - needle.length; i++) {
    var match = true;
    for (var j = 0; j < needle.length && match; j++) {
      match = haystack[i + j] == needle[j];
    }
    if (match) return i;
  }
  return -1;
}
