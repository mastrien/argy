sealed class MediaCoverSource {
  const MediaCoverSource();
}

final class NetworkCoverSource extends MediaCoverSource {
  const NetworkCoverSource(this.url);

  final String url;
}

final class LocalFileCoverSource extends MediaCoverSource {
  const LocalFileCoverSource(this.path);

  final String path;
}

MediaCoverSource? resolveMediaCoverSource(String? coverArtPath) {
  final trimmed = coverArtPath?.trim() ?? '';
  if (trimmed.isEmpty) return null;
  final scheme = Uri.tryParse(trimmed)?.scheme;
  if (scheme == 'http' || scheme == 'https') return NetworkCoverSource(trimmed);
  return LocalFileCoverSource(trimmed);
}
