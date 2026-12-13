import 'package:argy/domain/sync/sync_id.dart';
import 'package:argy/domain/sync/sync_wire.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sync_test_support.dart';

void main() {
  test('aceita os identificadores do Argy', () {
    for (final id in [
      'media-1700000000000-1',
      'pl-1700000000000-2',
      'playlist-1700000000000000',
      'a.b_c-d',
      'x' * 100,
    ]) {
      expect(isSafeSyncId(id), isTrue, reason: id);
    }
  });

  test('recusa o que sairia da pasta', () {
    for (final id in [
      '',
      '.',
      '..',
      '.oculto',
      'x/../..',
      r'x\y',
      'a b',
      'a%2F',
      'C:x',
      'x' * 101,
    ]) {
      expect(isSafeSyncId(id), isFalse, reason: id);
    }
  });

  test('uma biblioteca com um desses não entra', () {
    for (final bad in [
      library([track('x/../..')]),
      library([], [list('../p', [])]),
      library([], [
        list('p', ['a/b']),
      ]),
    ]) {
      expect(
        () => parseSyncLibrary(encodeSyncLibrary(bad)),
        throwsFormatException,
      );
    }
  });
}
