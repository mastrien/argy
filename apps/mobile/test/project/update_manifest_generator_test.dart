import 'dart:io';

import 'package:argy/domain/update/android_update_manifest.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/android_update_manifest_generator.dart';

const String _pubspec = '''
name: argy
version: 0.2.0+7
''';

void main() {
  late File apk;

  setUp(() {
    final directory = Directory.systemTemp.createTempSync('argy-gen-');
    addTearDown(() => directory.deleteSync(recursive: true));
    apk = File('${directory.path}/argy-mobile-0.2.0.apk')
      ..writeAsStringSync('abc');
  });

  Future<Map<String, Object?>> generate({
    String tag = 'mobile-v0.2.0',
    String pubspec = _pubspec,
  }) => buildAndroidUpdateManifest(
    tag: tag,
    apkPath: apk.path,
    repository: 'mastrien/argy',
    pubspecContents: pubspec,
    publishedAt: DateTime.utc(2026, 11, 29, 12),
  );

  test('gera um manifesto que o app aceita, com o sha256 real do APK', () async {
    final json = await generate();

    final manifest = AndroidUpdateManifest.parse(json);

    expect(manifest.version, '0.2.0');
    expect(
      manifest.sha256,
      'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
    );
    expect(
      manifest.apkUrl.toString(),
      'https://github.com/mastrien/argy/releases/download/mobile-v0.2.0/argy-mobile-0.2.0.apk',
    );
    expect(json['pub_date'], '2026-11-29T12:00:00.000Z');
  });

  test(
    'tag que diverge do pubspec ou sem prefixo mobile-v é recusada',
    () async {
      await expectLater(generate(tag: 'mobile-v0.3.0'), throwsFormatException);
      await expectLater(generate(tag: 'v0.2.0'), throwsFormatException);
      await expectLater(
        generate(pubspec: 'name: argy\n'),
        throwsFormatException,
      );
    },
  );

  test('readPubspecVersion tira o número de build e aceita pré-release', () {
    expect(readPubspecVersion('version: 1.4.2+9\n'), '1.4.2');
    expect(() => readPubspecVersion('version: 1.4.2\n'), throwsFormatException);
    expect(readPubspecVersion('version: 1.4.2-rc.1+9\n'), '1.4.2-rc.1');
    expect(() => readPubspecVersion('version: x\n'), throwsFormatException);
  });
}
