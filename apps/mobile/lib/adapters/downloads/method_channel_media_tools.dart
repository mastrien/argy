import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

import '../../domain/argy_error.dart';
import '../../domain/downloads/media_tool_arguments.dart';
import '../../services/download_cancel_token.dart';
import '../../services/media_tools_port.dart';

const String mediaToolsChannelName = 'dev.argy.mobile/media_tools';
const String mediaToolsProgressChannelName =
    'dev.argy.mobile/media_tools/progress';

/// Contrato com o lado nativo (youtubedl-android). Cada método recebe a lista
/// de argumentos já montada em Dart e devolve a saída padrão do processo:
///   runYtDlp(args) / runFfprobe(args) / runFfmpeg(args)
///   cancelOperation(operationId): mata o processo; a chamada pendente termina
///   com PlatformException.
/// O progresso chega pelo EventChannel como `{"id": <operationId>, "percent": n}`.
final class MethodChannelMediaTools implements MediaToolsPort {
  MethodChannelMediaTools({
    MethodChannel? channel,
    EventChannel? progressChannel,
    int Function()? operationIds,
  }) : _channel = channel ?? const MethodChannel(mediaToolsChannelName),
       _progress =
           progressChannel ?? const EventChannel(mediaToolsProgressChannelName),
       _nextOperationId = operationIds ?? _sequentialIds();

  final MethodChannel _channel;
  final EventChannel _progress;
  final int Function() _nextOperationId;
  final Map<int, ProgressCallback> _progressCallbacks = {};
  StreamSubscription<Object?>? _progressSubscription;

  static int Function() _sequentialIds() {
    var counter = 0;
    return () => ++counter;
  }

  @override
  Future<List<ProbedMediaEntry>> probeYoutubeEntries(String url) async {
    final output = await _run(
      'runYtDlp',
      buildYtDlpPlaylistProbeArguments(url),
    );
    return parseYoutubeProbeOutput(output, fallbackUrl: url);
  }

  @override
  Future<DownloadedTempVideo> downloadYoutubeTempVideo(
    String url,
    String stagingDirectory, {
    required ProgressCallback onProgress,
    required DownloadCancelToken cancelToken,
  }) async {
    final output = await _run(
      'runYtDlp',
      [
        ...buildYtDlpTempVideoDownloadArguments(
          url,
          '$stagingDirectory/temp.%(ext)s',
        ),
        // --print-json implica modo silencioso: sem --progress/--newline o
        // yt-dlp não emite as linhas "[download] x%" que a ponte converte em progresso.
        '--progress',
        '--newline',
        '--print-json',
      ],
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
    return parseYtDlpDownloadOutput(output, stagingDirectory);
  }

  @override
  Future<VideoInspection> inspectVideo(String videoPath) async {
    final output = await _run(
      'runFfprobe',
      buildFfprobeInspectArguments(videoPath),
    );
    return parseFfprobeOutput(output);
  }

  @override
  Future<String?> extractFrameCover(String videoPath, String coverPath) async {
    try {
      await _run(
        'runFfmpeg',
        buildFfmpegFrameCoverArguments(videoPath, coverPath),
      );
      return coverPath;
    } on ArgyToolExecutionError {
      return null;
    }
  }

  @override
  Future<void> convertToAudio(
    AudioConversionSpec spec, {
    required ProgressCallback onProgress,
    required DownloadCancelToken cancelToken,
  }) async {
    await _run(
      'runFfmpeg',
      buildFfmpegAudioConversionArguments(spec),
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
  }

  Future<String> _run(
    String method,
    List<String> arguments, {
    ProgressCallback? onProgress,
    DownloadCancelToken? cancelToken,
  }) async {
    if (cancelToken?.isCancelled ?? false) {
      throw ArgyToolExecutionError(
        '$method não iniciado: ${cancelToken!.reason}',
      );
    }
    final operationId = _nextOperationId();
    final stopListening = cancelToken?.onCancel(
      () => unawaited(_cancelNative(operationId)),
    );
    if (onProgress != null) {
      _listenForProgress();
      _progressCallbacks[operationId] = onProgress;
    }
    try {
      final output = await _channel.invokeMethod<String>(method, {
        'operationId': operationId,
        'arguments': arguments,
      });
      return output ?? '';
    } on PlatformException catch (error) {
      throw ArgyToolExecutionError(
        'Falha em $method: ${error.message ?? error.code}',
      );
    } finally {
      stopListening?.call();
      _progressCallbacks.remove(operationId);
    }
  }

  // Uma assinatura só, para a vida toda do app: cada `listen` de um
  // EventChannel troca o handler do canal e cada `cancel` o zera, o que
  // derrubaria o progresso de outra operação em andamento.
  void _listenForProgress() {
    _progressSubscription ??= _progress.receiveBroadcastStream().listen(
      _dispatchProgress,
      onError: (Object _) {},
    );
  }

  void _dispatchProgress(Object? event) {
    if (event is! Map) return;
    final id = event['id'];
    final percent = event['percent'];
    if (id is int && percent is int) _progressCallbacks[id]?.call(percent);
  }

  Future<void> _cancelNative(int operationId) async {
    try {
      await _channel.invokeMethod<void>('cancelOperation', {
        'operationId': operationId,
      });
    } on PlatformException {
      // O processo já pode ter terminado; a chamada pendente reporta o desfecho.
    }
  }
}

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
