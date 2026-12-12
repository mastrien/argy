import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// O bootstrap não expõe o sincronizador: a ligação é conferida na fonte.
void main() {
  test('a sincronização grava a posição antes e avisa o player depois', () {
    final entrypoint = File('lib/main.dart').readAsStringSync();

    expect(entrypoint, contains('beforeRead: playback.flushPosition'));
    expect(entrypoint, contains('playback.adoptLibrary('));
  });
}
