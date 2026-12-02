import 'dart:convert';

import '../../domain/argy_error.dart';
import '../../services/media_tools_port.dart';

List<ProbedMediaEntry> parseYoutubeProbeOutput(
  String output, {
  required String fallbackUrl,
}) {
  final json = _decodeObject(output, 'sondagem do YouTube');
  final entries = json['entries'];
  if (entries is! List) {
    return [_entryFrom(json, fallbackUrl)];
  }
  final parsed = [
    for (final entry in entries)
      if (entry is Map<String, Object?>) _entryFrom(entry, fallbackUrl),
  ];
  if (parsed.isEmpty) {
    throw const ArgyToolExecutionError('A playlist não tem itens para baixar.');
  }
  return parsed;
}

ProbedMediaEntry _entryFrom(Map<String, Object?> json, String fallbackUrl) {
  final id = json['id'];
  final rawUrl = json['webpage_url'] ?? json['url'];
  final url = rawUrl is String && rawUrl.startsWith('http')
      ? rawUrl
      : id is String
      ? 'https://www.youtube.com/watch?v=$id'
      : fallbackUrl;
  final duration = json['duration'];
  return ProbedMediaEntry(
    url: url,
    title: _stringOr(json['title'], 'Vídeo YouTube'),
    author: _stringOr(json['uploader'] ?? json['channel'], 'YouTube'),
    durationSeconds: duration is num ? duration.round() : 0,
  );
}

DownloadedTempVideo parseYtDlpDownloadOutput(
  String output,
  String stagingDirectory,
) {
  final lastJsonLine = output
      .split('\n')
      .lastWhere((line) => line.trim().startsWith('{'), orElse: () => '');
  final json = _decodeObject(lastJsonLine, 'download do YouTube');
  final path = _finalFilePath(json);
  if (path is! String || path.isEmpty) {
    throw const ArgyToolExecutionError(
      'O yt-dlp não informou o arquivo baixado.',
    );
  }
  final size = json['filesize'] ?? json['filesize_approx'];
  final duration = json['duration'];
  final basePath = path.substring(
    0,
    path.lastIndexOf('.') == -1 ? path.length : path.lastIndexOf('.'),
  );
  return DownloadedTempVideo(
    videoPath: path,
    bytes: size is num ? size.round() : 0,
    title: _stringOr(json['title'], ''),
    author: _stringOr(json['uploader'] ?? json['channel'], ''),
    durationSeconds: duration is num ? duration.round() : 0,
    coverJpgPath: '$basePath.jpg',
  );
}

// Com formatos separados (vídeo+áudio) o `_filename` é o de antes da mescla;
// o arquivo final está em `requested_downloads[0].filepath`.
Object? _finalFilePath(Map<String, Object?> json) {
  final requested = json['requested_downloads'];
  if (requested is List<Object?> && requested.isNotEmpty) {
    final first = requested.first;
    if (first is Map<String, Object?> && first['filepath'] is String) {
      return first['filepath'];
    }
  }
  return json['filepath'] ?? json['_filename'];
}

VideoInspection parseFfprobeOutput(String output) {
  final json = _decodeObject(output, 'ffprobe');
  final streams = json['streams'];
  final hasVideo =
      streams is List &&
      streams.any((s) => s is Map && s['codec_type'] == 'video');
  final format = json['format'];
  final rawDuration = format is Map ? format['duration'] : null;
  final duration = switch (rawDuration) {
    final String text => double.tryParse(text) ?? 0,
    final num number => number.toDouble(),
    _ => 0.0,
  };
  return VideoInspection(
    hasVideoStream: hasVideo,
    durationSeconds: duration.round(),
  );
}

String parseFfmpegAudioHashOutput(String output) {
  final match = RegExp(r'SHA256=([0-9a-fA-F]{64})').firstMatch(output);
  if (match == null) {
    throw const ArgyToolExecutionError(
      'O ffmpeg não retornou o hash do áudio.',
    );
  }
  return match.group(1)!.toLowerCase();
}

Map<String, Object?> _decodeObject(String raw, String context) {
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    decoded = null;
  }
  if (decoded is Map<String, Object?>) return decoded;
  throw ArgyToolExecutionError('Resposta inválida da $context.');
}

String _stringOr(Object? value, String fallback) =>
    value is String && value.trim().isNotEmpty ? value.trim() : fallback;
