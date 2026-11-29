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
}
