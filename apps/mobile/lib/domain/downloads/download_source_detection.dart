import '../argy_error.dart';
import '../media/media_source_provider.dart';

Uri _parseHttpUri(String rawUrl, String invalidMessage) {
  final parsed = Uri.tryParse(rawUrl.trim());
  if (parsed == null || !parsed.hasAuthority) {
    throw ArgyInvalidInputError(invalidMessage);
  }
  if (parsed.scheme != 'http' && parsed.scheme != 'https') {
    throw const ArgyInvalidInputError('Apenas URLs HTTP/HTTPS são suportadas.');
  }
  return parsed;
}

bool _isYoutubeHost(String host) =>
    host == 'youtu.be' ||
    host == 'youtube.com' ||
    host.endsWith('.youtube.com');

bool _isDriveHost(String host) =>
    host == 'drive.google.com' || host == 'docs.google.com';

MediaSourceProvider detectDownloadSourceProvider(String rawUrl) {
  final host = _parseHttpUri(
    rawUrl,
    'URL informada é inválida.',
  ).host.toLowerCase();
  if (_isYoutubeHost(host)) return MediaSourceProvider.youtube;
  if (_isDriveHost(host)) return MediaSourceProvider.googleDrive;
  throw const ArgyInvalidInputError(
    'Origem não suportada. Use links do YouTube ou Google Drive.',
  );
}

final RegExp _driveFileIdPattern = RegExp(r'^[A-Za-z0-9_-]+$');

String _validateDriveFileId(String rawId) {
  final trimmed = rawId.trim();
  if (!_driveFileIdPattern.hasMatch(trimmed)) {
    throw const ArgyInvalidInputError(
      'ID do arquivo do Google Drive inválido.',
    );
  }
  return trimmed;
}

String extractGoogleDriveFileId(String rawUrl) {
  final uri = _parseHttpUri(rawUrl, 'Link do Google Drive inválido.');
  if (!_isDriveHost(uri.host.toLowerCase())) {
    throw const ArgyInvalidInputError(
      'O link informado não pertence ao Google Drive.',
    );
  }
  final segments = uri.pathSegments;
  final marker = segments.indexOf('d');
  if (marker != -1 && marker + 1 < segments.length) {
    final candidate = segments[marker + 1];
    if (candidate.trim().isNotEmpty) return _validateDriveFileId(candidate);
  }
  final queryId = uri.queryParameters['id'];
  if (queryId != null && queryId.trim().isNotEmpty) {
    return _validateDriveFileId(queryId);
  }
  throw const ArgyInvalidInputError(
    'Não foi possível extrair o ID do arquivo no link do Google Drive.',
  );
}

final RegExp _canonicalIdPattern = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

String? extractYoutubeVideoId(String rawUrl) {
  final uri = Uri.tryParse(rawUrl.trim());
  if (uri == null ||
      !uri.hasAuthority ||
      (uri.scheme != 'http' && uri.scheme != 'https')) {
    return null;
  }
  final host = uri.host.toLowerCase();
  final segments = [
    for (final segment in uri.pathSegments)
      if (segment.isNotEmpty) segment,
  ];
  String? candidate;
  if (host == 'youtu.be') {
    candidate = segments.isNotEmpty ? segments.first : null;
  } else if (host == 'youtube.com' || host.endsWith('.youtube.com')) {
    final queryId = uri.queryParameters['v']?.trim();
    if (queryId != null && queryId.isNotEmpty) {
      candidate = queryId;
    } else if (segments.length >= 2 &&
        const {'shorts', 'embed', 'live', 'v'}.contains(segments.first)) {
      candidate = segments[1];
    }
  }
  final trimmed = candidate?.trim() ?? '';
  return _canonicalIdPattern.hasMatch(trimmed) ? trimmed : null;
}

/// Chave canônica por provedor e identificador do vídeo/arquivo, ignorando
/// parâmetros de playlist, tempo ou formato do link.
String? canonicalMediaSourceKey(MediaSourceProvider provider, String rawUrl) {
  switch (provider) {
    case MediaSourceProvider.youtube:
      final videoId = extractYoutubeVideoId(rawUrl);
      return videoId == null ? null : 'youtube:$videoId';
    case MediaSourceProvider.googleDrive:
      try {
        return 'google_drive:${extractGoogleDriveFileId(rawUrl)}';
      } on ArgyInvalidInputError {
        return null;
      }
  }
}

bool hasSameCanonicalSource({
  required MediaSourceProvider providerA,
  required String urlA,
  required MediaSourceProvider providerB,
  required String urlB,
}) {
  if (providerA != providerB) return false;
  final keyA = canonicalMediaSourceKey(providerA, urlA);
  final keyB = canonicalMediaSourceKey(providerB, urlB);
  if (keyA != null && keyB != null) return keyA == keyB;
  return urlA.trim().isNotEmpty && urlA.trim() == urlB.trim();
}
