import '../argy_error.dart';
import 'semantic_version.dart';

const String androidUpdateManifestAssetName = 'latest-android.json';
const String mobileReleaseTagPrefix = 'mobile-v';

final class AndroidUpdateManifest {
  const AndroidUpdateManifest({
    required this.version,
    required this.apkUrl,
    required this.sha256,
    this.notes,
    this.publishedAt,
  });

  final String version;
  final Uri apkUrl;
  final String sha256;
  final String? notes;
  final String? publishedAt;

  /// Campos obrigatórios: `version`, `apk_url` (https) e `sha256` (64 hex).
  /// Sem checksum válido o APK nunca chega ao instalador.
  static AndroidUpdateManifest parse(Map<String, Object?> json) {
    final version = _requiredString(json, 'version');
    if (SemanticVersion.tryParse(version) == null) {
      throw ArgyUpdateError('Versão inválida no manifesto: $version');
    }
    final apkUrl = Uri.tryParse(_requiredString(json, 'apk_url'));
    if (apkUrl == null || apkUrl.scheme != 'https' || apkUrl.host.isEmpty) {
      throw const ArgyUpdateError('apk_url do manifesto precisa ser HTTPS.');
    }
    final sha256 = _requiredString(json, 'sha256').toLowerCase();
    if (!isValidSha256Hex(sha256)) {
      throw const ArgyUpdateError('sha256 do manifesto é inválido.');
    }
    return AndroidUpdateManifest(
      version: version,
      apkUrl: apkUrl,
      sha256: sha256,
      notes: _optionalString(json, 'notes'),
      publishedAt: _optionalString(json, 'pub_date'),
    );
  }
}

final RegExp _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');

bool isValidSha256Hex(String value) => _sha256Pattern.hasMatch(value);

String _requiredString(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! String || value.trim().isEmpty) {
    throw ArgyUpdateError('Campo "$key" ausente no manifesto de atualização.');
  }
  return value.trim();
}

String? _optionalString(Map<String, Object?> json, String key) {
  final value = json[key];
  return value is String && value.trim().isNotEmpty ? value.trim() : null;
}
