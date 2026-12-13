import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// O bootstrap não expõe o sincronizador: a ligação é conferida na fonte.
void main() {
  test('a sincronização grava a posição antes e avisa o player depois', () {
    final entrypoint = File('lib/main.dart').readAsStringSync();

    expect(entrypoint, contains('await playback.flushPosition();'));
    expect(entrypoint, contains('await listening.flush();'));
    final renamed = entrypoint.indexOf('listening.adoptRenames(renames)');
    expect(renamed, isNot(-1));
    // O contador troca os id antes de o player avisar da fila nova.
    expect(entrypoint.indexOf('playback.adoptLibrary('), greaterThan(renamed));
  });
}
