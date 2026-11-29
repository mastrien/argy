import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

const String mobileTagPrefix = 'mobile-v';

/// Gera `latest-android.json` a partir do APK recém-compilado. Falha se a tag
/// não bater com a versão do `pubspec.yaml`, para nunca publicar `mobile-v0.3.0`
/// com um APK que se identifica como 0.2.0.
Future<Map<String, Object?>> buildAndroidUpdateManifest({
  required String tag,
  required String apkPath,
  required String repository,
  required String pubspecContents,
  required DateTime publishedAt,
  String? notes,
}) async {
  if (!tag.startsWith(mobileTagPrefix)) {
    throw FormatException('A tag "$tag" não começa com $mobileTagPrefix.');
  }
  final tagVersion = tag.substring(mobileTagPrefix.length);
  final pubspecVersion = readPubspecVersion(pubspecContents);
  if (tagVersion != pubspecVersion) {
    throw FormatException(
      'A tag diz $tagVersion, mas o pubspec.yaml está em $pubspecVersion.',
    );
  }
  final digest = await sha256.bind(File(apkPath).openRead()).first;
  // No Windows o caminho pode misturar `/` e o separador nativo.
  final apkName = File(apkPath).uri.pathSegments.last;
  return {
    'version': tagVersion,
    'notes': notes ?? 'Argy Mobile $tagVersion',
    'pub_date': publishedAt.toUtc().toIso8601String(),
    'apk_url': 'https://github.com/$repository/releases/download/$tag/$apkName',
    'sha256': digest.toString(),
  };
}

String readPubspecVersion(String pubspecContents) {
  final match = RegExp(
    r'^version:\s*(\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?)\+\d+\s*$',
    multiLine: true,
  ).firstMatch(pubspecContents);
  if (match == null) {
    throw const FormatException(
      'version do pubspec.yaml precisa ser X.Y.Z+N (o +N é o versionCode do Android).',
    );
  }
  return match.group(1)!;
}

Future<void> main(List<String> args) async {
  final options = _parseOptions(args);
  final manifest = await buildAndroidUpdateManifest(
    tag: options['tag']!,
    apkPath: options['apk']!,
    repository: options['repository']!,
    pubspecContents: File(
      options['pubspec'] ?? 'pubspec.yaml',
    ).readAsStringSync(),
    publishedAt: DateTime.now(),
  );
  File(options['out']!).writeAsStringSync(
    '${const JsonEncoder.withIndent('  ').convert(manifest)}\n',
  );
}

Map<String, String> _parseOptions(List<String> args) {
  final options = <String, String>{};
  for (var i = 0; i + 1 < args.length; i += 2) {
    options[args[i].replaceFirst('--', '')] = args[i + 1];
  }
  for (final required in ['tag', 'apk', 'repository', 'out']) {
    if (!options.containsKey(required)) {
      stderr.writeln(
        'Uso: dart run tool/android_update_manifest_generator.dart '
        '--tag mobile-vX.Y.Z --apk app.apk --repository dono/repo --out latest-android.json',
      );
      exit(64);
    }
  }
  return options;
}
