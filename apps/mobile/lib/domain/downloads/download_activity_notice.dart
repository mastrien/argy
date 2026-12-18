const String downloadActivityNoticeTitle = 'Argy está baixando';
const String uploadActivityNoticeTitle = 'Argy está enviando';
const String transferActivityNoticeTitle = 'Argy está transferindo';

String describeDownloadActivity(int pendingCount) => pendingCount == 1
    ? '1 download em andamento'
    : '$pendingCount downloads em andamento';

String describeUploadActivity(int pendingCount) => pendingCount == 1
    ? '1 faixa sendo enviada ao computador'
    : '$pendingCount faixas sendo enviadas ao computador';

class BackgroundTransferNotice {
  const BackgroundTransferNotice({required this.title, required this.text});

  final String title;
  final String text;

  @override
  bool operator ==(Object other) =>
      other is BackgroundTransferNotice &&
      other.title == title &&
      other.text == text;

  @override
  int get hashCode => Object.hash(title, text);
}

BackgroundTransferNotice? describeBackgroundTransferActivity({
  required int downloadsCount,
  required int uploadsCount,
}) {
  final safeDownloads = downloadsCount < 0 ? 0 : downloadsCount;
  final safeUploads = uploadsCount < 0 ? 0 : uploadsCount;
  if (safeDownloads == 0 && safeUploads == 0) return null;
  if (safeDownloads > 0 && safeUploads > 0) {
    final total = safeDownloads + safeUploads;
    return BackgroundTransferNotice(
      title: transferActivityNoticeTitle,
      text: '$total transferências em andamento',
    );
  }
  if (safeUploads > 0) {
    return BackgroundTransferNotice(
      title: uploadActivityNoticeTitle,
      text: describeUploadActivity(safeUploads),
    );
  }
  return BackgroundTransferNotice(
    title: downloadActivityNoticeTitle,
    text: describeDownloadActivity(safeDownloads),
  );
}
