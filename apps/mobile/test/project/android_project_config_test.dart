import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _readProjectFile(String path) => File(path).readAsStringSync();

void main() {
  final manifest = _readProjectFile('android/app/src/main/AndroidManifest.xml');
  final gradle = _readProjectFile('android/app/build.gradle.kts');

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
      expect(manifest, contains('"android.permission.$permission"'));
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
    expect(gradle, contains('applicationId = "dev.mastrien.argy"'));
    expect(gradle, contains('minSdk = maxOf(flutter.minSdkVersion, 24)'));
    expect(manifest, contains('android:label="Argy"'));
  });
}
