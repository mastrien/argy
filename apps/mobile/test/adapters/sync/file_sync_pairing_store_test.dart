import 'dart:io';

import 'package:argy/adapters/sync/file_sync_pairing_store.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/sync/sync_pairing.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_sync_ports.dart';

void main() {
  late Directory root;
  late FileSyncPairingStore store;

  setUp(() {
    root = Directory.systemTemp.createTempSync('argy-pairing-');
    store = FileSyncPairingStore('${root.path}/argy_sync');
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('guarda, relê e apaga o pareamento', () async {
    expect(await store.read(), isNull);

    await store.save(parseSyncPairing(sampleSyncQr));
    final restored = await store.read();

    expect(restored?.token, parseSyncPairing(sampleSyncQr).token);
    await store.clear();
    await store.clear();
    expect(await store.read(), isNull);
  });

  test('arquivo estragado vale como sem pareamento', () async {
    Directory('${root.path}/argy_sync').createSync();
    File('${root.path}/argy_sync/pairing.json').writeAsStringSync('{');

    expect(await store.read(), isNull);
  });

  test('falha de disco vira erro de persistência', () async {
    File('${root.path}/argy_sync').writeAsStringSync('no lugar da pasta');

    await expectLater(
      store.save(parseSyncPairing(sampleSyncQr)),
      throwsA(isA<ArgyPersistenceError>()),
    );
  });
}
