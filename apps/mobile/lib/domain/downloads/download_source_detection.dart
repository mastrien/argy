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
