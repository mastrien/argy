sealed class GoogleDriveFetchOutcome {
  const GoogleDriveFetchOutcome();
}

final class GoogleDriveVideoDownloaded extends GoogleDriveFetchOutcome {
  const GoogleDriveVideoDownloaded({
    required this.bytesWritten,
    required this.confirmedVirusScan,
    required this.isSizeVerified,
    this.fileName,
  });

  final int bytesWritten;
  final bool confirmedVirusScan;

  /// O servidor informou o tamanho e todos os bytes chegaram. Sem isso, um
  /// corpo que acaba cedo é indistinguível de um completo.
  final bool isSizeVerified;
  final String? fileName;
}

final class GoogleDriveRejectedNonVideo extends GoogleDriveFetchOutcome {
  const GoogleDriveRejectedNonVideo(this.reason);

  final String reason;
}
