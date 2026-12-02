import '../domain/downloads/media_tool_arguments.dart';
import 'download_cancel_token.dart';

typedef ProgressCallback = void Function(int percent);

final class ProbedMediaEntry {
  const ProbedMediaEntry({
    required this.url,
    required this.title,
    required this.author,
    required this.durationSeconds,
  });

  final String url;
  final String title;
  final String author;
  final int durationSeconds;
}

final class DownloadedTempVideo {
  const DownloadedTempVideo({
    required this.videoPath,
    required this.bytes,
    required this.title,
    required this.author,
    required this.durationSeconds,
    this.coverJpgPath,
  });

  final String videoPath;
  final int bytes;
  final String title;
  final String author;
  final int durationSeconds;
  final String? coverJpgPath;
}

final class VideoInspection {
  const VideoInspection({
    required this.hasVideoStream,
    required this.durationSeconds,
  });

  final bool hasVideoStream;
  final int durationSeconds;
}

/// Executa yt-dlp, ffprobe e ffmpeg (no Android, via youtubedl-android).
/// Falhas são lançadas como `ArgyToolExecutionError`. Os callbacks de
/// progresso só informam; cancelar é pelo `cancelToken`, que deve interromper
/// o processo e fazer a chamada terminar com `ArgyToolExecutionError`.
abstract interface class MediaToolsPort {
  Future<List<ProbedMediaEntry>> probeYoutubeEntries(String url);

  Future<DownloadedTempVideo> downloadYoutubeTempVideo(
    String url,
    String stagingDirectory, {
    required ProgressCallback onProgress,
    required DownloadCancelToken cancelToken,
  });

  Future<VideoInspection> inspectVideo(String videoPath);

  /// Devolve `null` quando não foi possível extrair um quadro.
  Future<String?> extractFrameCover(String videoPath, String coverPath);

  /// Grava uma cópia com novos título e autor, sem reconverter o áudio.
  Future<void> rewriteAudioTags(AudioTagRewriteSpec spec);

  /// Calcula o SHA-256 do stream de áudio sem considerar tags nem capa.
  Future<String> computeAudioStreamHash(
    String audioPath, {
    DownloadCancelToken? cancelToken,
  });

  Future<void> convertToAudio(
    AudioConversionSpec spec, {
    required ProgressCallback onProgress,
    required DownloadCancelToken cancelToken,
  });
}
