import 'dart:async';
import 'dart:convert';

import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/downloads/media_tool_arguments.dart';
import 'package:argy/services/download_cancel_token.dart';
import 'package:argy/services/media_tools_port.dart';
import 'package:crypto/crypto.dart';

import 'in_memory_download_workspace.dart';

class FakeMediaTools implements MediaToolsPort {
  FakeMediaTools(this.workspace);

  final InMemoryDownloadWorkspace workspace;

  List<ProbedMediaEntry> probedEntries = const [];
  VideoInspection inspection = const VideoInspection(
    hasVideoStream: true,
    durationSeconds: 300,
  );
  int downloadedDurationSeconds = 240;
  String? frameCoverResult;
  Object? downloadError;
  Object? convertError;
  Object? inspectError;
  int inspectCalls = 0;
  Completer<void>? convertGate;
  Completer<void>? downloadGate;
  Completer<void>? probeGate;
  Object? probeError;
  final List<String> probeStarts = [];
  final List<AudioConversionSpec> conversions = [];
  final List<DownloadCancelToken> downloadTokens = [];
  final List<DownloadCancelToken> conversionTokens = [];
  final List<String> downloadStarts = [];
  int concurrentDownloads = 0;
  int peakConcurrentDownloads = 0;
  List<int> progressToReport = const [50, 100];
  void Function()? onConvertStart;
  void Function()? onDownloadDone;

  /// Quando verdadeiro, a ferramenta ignora o cancelamento e termina bem.
  bool ignoresCancellation = false;

  /// O processo nativo morto pelo cancelamento faz a chamada falhar.
  void _failIfKilled(DownloadCancelToken token) {
    if (token.isCancelled && !ignoresCancellation) {
      throw const ArgyToolExecutionError('processo interrompido');
    }
  }

  static String stagingOf(String videoPath) =>
      videoPath.substring(0, videoPath.lastIndexOf('/'));

  @override
  Future<List<ProbedMediaEntry>> probeYoutubeEntries(String url) async {
    probeStarts.add(url);
    await probeGate?.future;
    if (probeError case final Object error) throw error;
    return probedEntries;
  }

  @override
  Future<DownloadedTempVideo> downloadYoutubeTempVideo(
    String url,
    String stagingDirectory, {
    required ProgressCallback onProgress,
    required DownloadCancelToken cancelToken,
  }) async {
    downloadStarts.add(url);
    downloadTokens.add(cancelToken);
    concurrentDownloads++;
    if (concurrentDownloads > peakConcurrentDownloads) {
      peakConcurrentDownloads = concurrentDownloads;
    }
    try {
      final jobId = stagingDirectory.split('/').last;
      workspace.simulateToolOutput(jobId, 'temp.mp4', List.filled(2048, 1));
      workspace.simulateToolOutput(jobId, 'temp.jpg', [9, 9, 9]);
      await downloadGate?.future;
      progressToReport.forEach(onProgress);
      _failIfKilled(cancelToken);
      if (downloadError case final Object error) throw error;
      onDownloadDone?.call();
      return DownloadedTempVideo(
        videoPath: '$stagingDirectory/temp.mp4',
        bytes: 2048,
        title: 'Título do vídeo',
        author: 'Canal',
        durationSeconds: downloadedDurationSeconds,
        coverJpgPath: '$stagingDirectory/temp.jpg',
      );
    } finally {
      concurrentDownloads--;
    }
  }

  @override
  Future<VideoInspection> inspectVideo(String videoPath) async {
    inspectCalls++;
    if (inspectError case final Object error) throw error;
    return inspection;
  }

  @override
  Future<String?> extractFrameCover(String videoPath, String coverPath) async {
    final result = frameCoverResult;
    if (result == null) return null;
    final jobId = stagingOf(videoPath).split('/').last;
    workspace.simulateToolOutput(jobId, 'cover.jpg', [7, 7]);
    return result;
  }

  final List<AudioTagRewriteSpec> tagRewrites = [];
  Object? tagRewriteError;
  Completer<void>? tagRewriteGate;

  /// Simula o arquivo que o ffmpeg gravaria.
  void Function(AudioTagRewriteSpec spec)? onTagRewrite;

  @override
  Future<void> rewriteAudioTags(AudioTagRewriteSpec spec) async {
    tagRewrites.add(spec);
    onTagRewrite?.call(spec);
    await tagRewriteGate?.future;
    if (tagRewriteError case final Object error) throw error;
  }

  final Map<String, String> audioHashesByPath = {};
  final List<String> audioHashCalls = [];
  Completer<void>? audioHashGate;
  Object? audioHashError;
  void Function(String audioPath)? onComputeAudioHash;

  @override
  Future<String> computeAudioStreamHash(
    String audioPath, {
    DownloadCancelToken? cancelToken,
  }) async {
    audioHashCalls.add(audioPath);
    onComputeAudioHash?.call(audioPath);
    await audioHashGate?.future;
    if (cancelToken != null) _failIfKilled(cancelToken);
    if (audioHashError case final Object error) throw error;
    return audioHashesByPath[audioPath] ??
        sha256.convert(utf8.encode(audioPath)).toString();
  }

  @override
  Future<void> convertToAudio(
    AudioConversionSpec spec, {
    required ProgressCallback onProgress,
    required DownloadCancelToken cancelToken,
  }) async {
    conversions.add(spec);
    conversionTokens.add(cancelToken);
    onConvertStart?.call();
    await convertGate?.future;
    progressToReport.forEach(onProgress);
    _failIfKilled(cancelToken);
    if (convertError case final Object error) throw error;
    workspace.files[spec.outputAudioPath] = utf8.encode(
      spec.title.isEmpty ? 'audio' : spec.title,
    );
  }
}

ArgyToolExecutionError toolFailure(String message) =>
    ArgyToolExecutionError(message);
