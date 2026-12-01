import 'dart:io';

import 'package:argy/adapters/media/local_audio_file_store.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;
  const store = LocalAudioFileStore();

  setUp(() => root = Directory.systemTemp.createTempSync('argy-audio-'));
  tearDown(() => root.deleteSync(recursive: true));

  test('substitui o arquivo existente e remove a origem', () async {
    final target = File('${root.path}/a.mp3')..writeAsBytesSync([1, 1]);
    final source = File('${root.path}/.argy-retag-a.mp3')
      ..writeAsBytesSync([2, 2, 2]);

    await store.replace(source.path, target.path);

    expect(target.readAsBytesSync(), [2, 2, 2]);
    expect(source.existsSync(), isFalse);
    expect(await store.sizeBytes(target.path), 3);
    expect(await store.sizeBytes(source.path), isNull);
  });

  test('troca impossível é erro tipado e preserva o destino', () async {
    final target = File('${root.path}/a.mp3')..writeAsBytesSync([1, 1]);

    await expectLater(
      store.replace('${root.path}/nao-existe.mp3', target.path),
      throwsA(isA<ArgyPersistenceError>()),
    );

    expect(target.readAsBytesSync(), [1, 1]);
  });

  test('apagar ignora o que não existe', () async {
    final file = File('${root.path}/b.mp3')..writeAsBytesSync([1]);

    await store.deleteIfExists(file.path);
    await store.deleteIfExists(file.path);

    expect(file.existsSync(), isFalse);
  });
}
