int computeApkDownloadPercent(int downloadedBytes, int? totalBytes) {
  if (totalBytes == null || totalBytes <= 0 || downloadedBytes <= 0) return 0;
  final percent = (downloadedBytes * 100 / totalBytes).round();
  return percent.clamp(0, 100);
}
