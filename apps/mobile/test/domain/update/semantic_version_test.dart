import 'package:argy/domain/update/semantic_version.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('isNewerSemanticVersion', () {
    test('compara major, minor e patch numericamente', () {
      expect(isNewerSemanticVersion('0.1.0', '0.2.0'), isTrue);
      expect(isNewerSemanticVersion('0.1.0', '0.1.1'), isTrue);
      expect(isNewerSemanticVersion('0.9.0', '0.10.0'), isTrue);
      expect(isNewerSemanticVersion('1.9.9', '2.0.0'), isTrue);
      expect(isNewerSemanticVersion('1.2.0', '1.2.0'), isFalse);
      expect(isNewerSemanticVersion('1.2.1', '1.2.0'), isFalse);
      expect(isNewerSemanticVersion('2.0.0', '1.99.99'), isFalse);
    });

    test('aceita prefixo v e ignora metadados de build', () {
      expect(isNewerSemanticVersion('v0.1.0', 'v0.1.1'), isTrue);
      expect(isNewerSemanticVersion('0.1.0+1', '0.1.0+2'), isFalse);
      expect(isNewerSemanticVersion('0.1.0+5', '0.1.1+1'), isTrue);
    });

    test('pré-release vem antes da versão final', () {
      expect(isNewerSemanticVersion('1.0.0-rc.1', '1.0.0'), isTrue);
      expect(isNewerSemanticVersion('1.0.0', '1.0.0-rc.1'), isFalse);
      expect(isNewerSemanticVersion('1.0.0-alpha', '1.0.0-beta'), isTrue);
      expect(isNewerSemanticVersion('1.0.0-rc.2', '1.0.0-rc.10'), isTrue);
      expect(isNewerSemanticVersion('1.0.0-1', '1.0.0-alpha'), isTrue);
      expect(isNewerSemanticVersion('1.0.0-alpha', '1.0.0-alpha.1'), isTrue);
    });

    test('versão inválida em qualquer lado nunca é mais nova', () {
      for (final bad in [
        '',
        'abc',
        '1.2',
        '1.2.x',
        '1.2.3.4',
        '1..3',
        '1.0.0-',
      ]) {
        expect(isNewerSemanticVersion(bad, '9.9.9'), isFalse, reason: bad);
        expect(isNewerSemanticVersion('0.0.1', bad), isFalse, reason: bad);
      }
    });
  });

  test('tryParse separa as partes', () {
    final version = SemanticVersion.tryParse(' v1.2.3-rc.1+build.7 ')!;

    expect([version.major, version.minor, version.patch], [1, 2, 3]);
    expect(version.preRelease, ['rc', '1']);
    expect(SemanticVersion.tryParse('1.2.3')!.preRelease, isEmpty);
  });
}
