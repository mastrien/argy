import 'dart:async';

import 'package:flutter/services.dart';

import '../../domain/argy_error.dart';
import '../../domain/downloads/media_tool_arguments.dart';
import '../../domain/downloads/yt_dlp_diagnostics.dart';
import '../../services/download_cancel_token.dart';
import '../../services/media_tools_port.dart';
import '../../services/yt_dlp_update_ports.dart';
import 'media_tool_output_parsers.dart';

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
    this._ytDlpRuns = const UnguardedYtDlpRuns(),
  }) : _channel = channel ?? const MethodChannel(mediaToolsChannelName),
       _progress =
           progressChannel ?? const EventChannel(mediaToolsProgressChannelName),
       _nextOperationId = operationIds ?? _sequentialIds();

  final MethodChannel _channel;
  final EventChannel _progress;
  final int Function() _nextOperationId;
  final YtDlpRunGuard _ytDlpRuns;
  final Map<int, ProgressCallback> _progressCallbacks = {};
  StreamSubscription<Object?>? _progressSubscription;

  static int Function() _sequentialIds() {
    var counter = 0;
    return () => ++counter;
  }

  @override
  Future<List<ProbedMediaEntry>> probeYoutubeEntries(String url) async {
    final output = await _runYtDlp(buildYtDlpPlaylistProbeArguments(url));
    return parseYoutubeProbeOutput(output, fallbackUrl: url);
  }

  @override
  Future<DownloadedTempVideo> downloadYoutubeTempVideo(
    String url,
    String stagingDirectory, {
    required ProgressCallback onProgress,
    required DownloadCancelToken cancelToken,
  }) async {
    final output = await _runYtDlp(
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
  Future<void> rewriteAudioTags(AudioTagRewriteSpec spec) async {
    await _run('runFfmpeg', buildFfmpegTagRewriteArguments(spec));
  }

  @override
  Future<String> computeAudioStreamHash(
    String audioPath, {
    DownloadCancelToken? cancelToken,
  }) async {
    final output = await _run(
      'runFfmpeg',
      buildFfmpegAudioStreamHashArguments(audioPath),
      cancelToken: cancelToken,
    );
    return parseFfmpegAudioHashOutput(output);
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

  Future<String> _runYtDlp(
    List<String> arguments, {
    ProgressCallback? onProgress,
    DownloadCancelToken? cancelToken,
  }) => _ytDlpRuns.run(cancelToken: cancelToken, () async {
    Future<String> attempt(List<String> network) => _run(
      'runYtDlp',
      ['-v', ...network, ...arguments],
      onProgress: onProgress,
      cancelToken: cancelToken,
    );

    // Medido em aparelho: sem isto, cada requisição esperava ~160 s numa rede
    // com IPv6 que não respondia, porque o Python tenta um endereço por vez.
    try {
      return await attempt(const ['--force-ipv4']);
    } on ArgyToolExecutionError catch (failure) {
      // Cancelado não repete: `_run` recusa iniciar com o token cancelado.
      if (!isUnreachableNetworkFailure(failure.toolOutput)) rethrow;
      try {
        return await attempt(const []);
      } on ArgyToolExecutionError catch (retryFailure) {
        // A causa da primeira tentativa não pode sumir do histórico.
        throw ArgyToolExecutionError(
          retryFailure.message,
          toolOutput: retryFailure.toolOutput,
          diagnostics: [
            'Com --force-ipv4: ${failure.message}',
            ...retryFailure.diagnostics,
          ],
        );
      }
    }
  });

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
      throw _toolFailure(method, error.message ?? error.code);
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

ArgyToolExecutionError _toolFailure(String method, String output) {
  if (method != 'runYtDlp') {
    return ArgyToolExecutionError(
      'Falha em $method: $output',
      toolOutput: output,
    );
  }
  final report = summarizeYtDlpFailure(output);
  return ArgyToolExecutionError(
    'Falha em $method: ${report.summary}',
    diagnostics: report.details,
    toolOutput: output,
  );
}
