/// Vídeo temporário já validado e pronto para a extração de áudio.
final class DownloadedSource {
  const DownloadedSource({
    required this.videoPath,
    required this.title,
    required this.author,
    required this.durationSeconds,
    this.coverPath,
  });

  final String videoPath;
  final String title;
  final String author;
  final int durationSeconds;
  final String? coverPath;
}
