import 'android_update_manifest.dart';

/// Releases do Desktop (`v*`) e do Android (`mobile-v*`) convivem no mesmo
/// repositório, então `releases/latest` não serve: o manifesto vem da release
/// `mobile-v*` mais recente que o publique.
Uri? selectAndroidManifestUrl(List<Object?> releases) {
  final candidates = <({String publishedAt, Uri url})>[];
  for (final release in releases) {
    if (release is! Map<String, Object?>) continue;
    final tag = release['tag_name'];
    if (tag is! String || !tag.startsWith(mobileReleaseTagPrefix)) continue;
    if (release['draft'] == true || release['prerelease'] == true) continue;
    final url = _manifestAssetUrl(release['assets']);
    if (url == null) continue;
    final published = release['published_at'];
    candidates.add((
      publishedAt: published is String ? published : '',
      url: url,
    ));
  }
  if (candidates.isEmpty) return null;
  candidates.sort((a, b) => b.publishedAt.compareTo(a.publishedAt));
  return candidates.first.url;
}

Uri? _manifestAssetUrl(Object? assets) {
  if (assets is! List<Object?>) return null;
  for (final asset in assets) {
    if (asset is! Map<String, Object?>) continue;
    if (asset['name'] != androidUpdateManifestAssetName) continue;
    final url = asset['browser_download_url'];
    final parsed = url is String ? Uri.tryParse(url) : null;
    if (parsed != null && parsed.scheme == 'https') return parsed;
  }
  return null;
}
