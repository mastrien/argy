import 'dart:io';

import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/mobile_runtime_health.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('normaliza a versão válida', () {
    final health = evaluateMobileRuntimeHealth('  0.1.0 ');

    expect(health.appName, 'Argy');
    expect(health.appVersion, '0.1.0');
  });

  test('rejeita versão em branco com erro tipado', () {
    expect(
      () => evaluateMobileRuntimeHealth('   '),
      throwsA(isA<ArgyInvalidInputError>()),
    );
  });

  test('constante de versão acompanha o pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final declared = RegExp(
      r'^version:\s*([^+\s]+)',
      multiLine: true,
    ).firstMatch(pubspec)?.group(1);

    expect(argyMobileAppVersion, declared);
  });
}
