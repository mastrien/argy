import 'dart:convert';
import 'dart:io';

import '../../domain/argy_error.dart';
import '../../domain/update/android_update_manifest.dart';
import '../../domain/update/github_release_selection.dart';
import '../../services/update_ports.dart';

const String argyReleasesApiUrl =
    'https://api.github.com/repos/mastrien/argy/releases?per_page=100';

typedef JsonFetcher = Future<Object?> Function(Uri url);

final class GitHubAndroidManifestSource implements AndroidUpdateManifestSource {
  GitHubAndroidManifestSource({
    HttpClient? client,
    Uri? releasesUrl,
    this._fetchJson,
  }) : _client = client ?? HttpClient(),
       _releasesUrl = releasesUrl ?? Uri.parse(argyReleasesApiUrl) {
    _client.connectionTimeout = const Duration(seconds: 30);
  }

  final HttpClient _client;
  final Uri _releasesUrl;
  final JsonFetcher? _fetchJson;

  @override
  Future<AndroidUpdateManifest?> fetchLatest() async {
    final releases = await _getJson(_releasesUrl);
    final manifestUrl = selectAndroidManifestUrl(
      releases is List<Object?> ? releases : const [],
    );
    if (manifestUrl == null) return null;
    final manifest = await _getJson(manifestUrl);
    if (manifest is! Map<String, Object?>) {
      throw const ArgyUpdateError('Manifesto de atualização inválido.');
    }
    return AndroidUpdateManifest.parse(manifest);
  }

  Future<Object?> _getJson(Uri url) async {
    final injected = _fetchJson;
    if (injected != null) return injected(url);
    try {
      final request = await _client.getUrl(url);
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw ArgyUpdateError(
          'Não foi possível consultar as atualizações (HTTP ${response.statusCode}).',
        );
      }
      return jsonDecode(await utf8.decodeStream(response));
    } on IOException catch (error) {
      throw ArgyUpdateError('Falha de rede ao consultar atualizações: $error');
    } on FormatException {
      throw const ArgyUpdateError('Resposta de atualização ilegível.');
    }
  }
}
