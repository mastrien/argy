sealed class GoogleDriveFetchOutcome {
  const GoogleDriveFetchOutcome();
}

final class GoogleDriveVideoDownloaded extends GoogleDriveFetchOutcome {
  const GoogleDriveVideoDownloaded({
    required this.bytesWritten,
    required this.confirmedVirusScan,
    this.fileName,
  });

  final int bytesWritten;
  final bool confirmedVirusScan;
  final String? fileName;
}

final class GoogleDriveRejectedNonVideo extends GoogleDriveFetchOutcome {
  const GoogleDriveRejectedNonVideo(this.reason);

  final String reason;
}
