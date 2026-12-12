import 'dart:io';

import 'package:argy/adapters/sync/file_sync_base_store.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../domain/sync/sync_test_support.dart';

void main() {
  late Directory root;
  late FileSyncBaseStore store;

  setUp(() {
    root = Directory.systemTemp.createTempSync('argy-base-');
    store = FileSyncBaseStore('${root.path}/argy_sync');
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('guarda uma base por computador', () async {
    await store.save('pc-1', library([track('a')]));
    await store.save('pc-2', library([track('b')]));

    expect((await store.read('pc-1'))?.tracks.single.id, 'a');
    expect((await store.read('pc-2'))?.tracks.single.id, 'b');
    expect(await store.read('pc-3'), isNull);
  });

  test('base estragada vale como primeira vez', () async {
    Directory('${root.path}/argy_sync').createSync();
    File('${root.path}/argy_sync/base-pc.json').writeAsStringSync('{');

    expect(await store.read('pc'), isNull);
  });

  test('a identificação do computador nunca vira caminho', () async {
    for (final id in ['../fora', 'a/b', '']) {
      await expectLater(
        store.save(id, library()),
        throwsA(isA<ArgyInvalidInputError>()),
      );
    }
  });
}
