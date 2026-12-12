import 'dart:io';

import 'package:argy/domain/appearance/argy_base_color_tokens.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/project_file_source.dart';

List<String> _gradleAssignments(String gradle, String property) => [
  for (final match in RegExp(
    r'^\s*' + property + r'\s*=\s*(.+?)\s*$',
    multiLine: true,
  ).allMatches(gradle))
    match.group(1)!,
];

void main() {
  final manifest = readXmlWithoutComments(
    'android/app/src/main/AndroidManifest.xml',
  );
  final gradle = readKotlinWithoutComments('android/app/build.gradle.kts');

  test('manifest de release declara as permissões do app', () {
    const requiredPermissions = [
      'INTERNET',
      'WAKE_LOCK',
      'POST_NOTIFICATIONS',
      'FOREGROUND_SERVICE',
      'FOREGROUND_SERVICE_MEDIA_PLAYBACK',
      'FOREGROUND_SERVICE_DATA_SYNC',
      'WRITE_EXTERNAL_STORAGE',
    ];

    for (final permission in requiredPermissions) {
      final declaration = RegExp(
        r'<uses-permission\s+android:name="android\.permission\.'
        '$permission"',
      );
      expect(manifest, matches(declaration), reason: permission);
    }
  });

  test('o vídeo mantido fica fora do backup automático', () {
    expect(manifest, contains('android:fullBackupContent="@xml/backup_rules"'));
    expect(
      manifest,
      contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
    );
    const exclusion = '<exclude domain="file" path="argy_staging/" />';
    const resources = 'android/app/src/main/res/xml';
    expect(
      exclusion
          .allMatches(readXmlWithoutComments('$resources/backup_rules.xml'))
          .length,
      1,
    );
    expect(
      exclusion
          .allMatches(
            readXmlWithoutComments('$resources/data_extraction_rules.xml'),
          )
          .length,
      2,
    );
  });

  test('a abertura apaga o temporário antigo do cache', () {
    final entrypoint = removeWholeLineDartComments(
      File('lib/main.dart').readAsStringSync(),
    );

    expect(
      entrypoint,
      contains(
        "await discardLegacyStaging('${r'${cache.path}'}/argy_staging');",
      ),
    );
  });

  test('o vídeo mantido fica fora do cache do Android', () {
    final entrypoint = removeWholeLineDartComments(
      File('lib/main.dart').readAsStringSync(),
    );

    expect(
      entrypoint,
      contains("stagingRoot: '${r'${support.path}'}/argy_staging'"),
    );
  });

  test('o token do pareamento fica fora do backup', () {
    const resources = 'android/app/src/main/res/xml';
    const exclusion = '<exclude domain="file" path="argy_sync/" />';
    final legacy = readXmlWithoutComments('$resources/backup_rules.xml');
    final current = readXmlWithoutComments(
      '$resources/data_extraction_rules.xml',
    );

    expect(legacy, contains(exclusion));
    expect(exclusion.allMatches(current), hasLength(2));
    expect(
      File('lib/main.dart').readAsStringSync(),
      contains("FileSyncPairingStore('${r'${support.path}'}/argy_sync')"),
    );
  });

  test('escrita em armazenamento externo fica restrita até a API 28', () {
    final storagePermission = RegExp(
      r'android\.permission\.WRITE_EXTERNAL_STORAGE"\s+'
      r'android:maxSdkVersion="28"',
    );

    expect(manifest, matches(storagePermission));
  });

  test('identidade e minSdk exigido pelo youtubedl-android', () {
    expect(_gradleAssignments(gradle, 'applicationId'), [
      '"dev.mastrien.argy"',
    ]);
    expect(_gradleAssignments(gradle, 'minSdk'), [
      'maxOf(flutter.minSdkVersion, 24)',
    ]);
    expect(manifest, contains('android:label="Argy"'));
  });

  test('abertura usa o fundo do tema escuro em qualquer modo do sistema', () {
    const resources = 'android/app/src/main/res';
    final argb = darkBaseColorTokens['background']!.toArgb32();
    final hex = (argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0');

    expect(
      readXmlWithoutComments('$resources/values/colors.xml').toLowerCase(),
      contains('<color name="argy_background">#$hex</color>'),
    );
    for (final drawable in ['drawable', 'drawable-v21']) {
      expect(
        readXmlWithoutComments('$resources/$drawable/launch_background.xml'),
        contains('android:drawable="@color/argy_background"'),
      );
    }
    for (final values in ['values', 'values-night']) {
      expect(
        readXmlWithoutComments('$resources/$values/styles.xml'),
        isNot(contains('Theme.Light')),
      );
    }
  });
}
