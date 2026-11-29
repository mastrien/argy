import '../media/audio_output_format.dart';

String sanitizeAudioFileName(String raw) {
  final cleaned = raw
      .replaceAll(RegExp(r'[^\p{L}\p{N} _-]', unicode: true), '_')
      .trim();
  if (cleaned.isEmpty) return 'argy_audio';
  return cleaned.length > 80 ? cleaned.substring(0, 80) : cleaned;
}

String buildAudioOutputPath({
  required String outputDirectory,
  required String title,
  required String mediaId,
  required AudioOutputFormat format,
}) {
  final directory = outputDirectory.endsWith('/')
      ? outputDirectory.substring(0, outputDirectory.length - 1)
      : outputDirectory;
  return '$directory/${sanitizeAudioFileName(title)}_$mediaId.${format.name}';
}

final RegExp _videoExtension = RegExp(
  r'\.(mp4|mkv|webm|avi|mov|flv|m4v)$',
  caseSensitive: false,
);

String titleFromVideoFileName(String fileName) =>
    fileName.trim().replaceFirst(_videoExtension, '');
