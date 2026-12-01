/// Nome do zipapp na release oficial, o mesmo formato que o app embute.
const String ytDlpAssetName = 'yt-dlp';

final RegExp _checksumLine = RegExp(r'^([0-9a-fA-F]{64})\s+\*?(\S+)\s*$');

/// SHA-256 de [assetName] no `SHA2-256SUMS`, ou `null` se não houver.
String? findSha256Checksum(String sums, {String assetName = ytDlpAssetName}) {
  for (final line in sums.split('\n')) {
    final match = _checksumLine.firstMatch(line.trimRight());
    if (match != null && match.group(2) == assetName) {
      return match.group(1)!.toLowerCase();
    }
  }
  return null;
}
