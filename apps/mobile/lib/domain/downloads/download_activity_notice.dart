const String downloadActivityNoticeTitle = 'Argy está baixando';

String describeDownloadActivity(int pendingCount) => pendingCount == 1
    ? '1 download em andamento'
    : '$pendingCount downloads em andamento';
