import 'dart:async';

import '../domain/downloads/download_job.dart';
import '../domain/downloads/download_job_stage.dart';
import '../domain/downloads/download_source_detection.dart';
import '../domain/downloads/link_submission_failure.dart';
import '../domain/media/audio_output_format.dart';
import '../domain/media/media_category.dart';
import '../domain/media/media_source_provider.dart';
import 'app_settings_port.dart';
import 'download_cancel_token.dart';
import 'download_job_recorder.dart';
import 'download_job_repository_port.dart';
import 'download_pipeline.dart';
import 'download_source_acquirer.dart';
import 'media_tools_port.dart';
import 'retained_downloads.dart';

const int maxConcurrentDownloadJobs = 2;

class DownloadQueue {
  DownloadQueue({
    required this.repository,
    required this._tools,
    required this._settings,
    required this._pipeline,
    required this._retained,
    required this._recorder,
    required this._newId,
    required this._clock,
    this.maxConcurrent = maxConcurrentDownloadJobs,
  });

  final DownloadJobRepositoryPort repository;
  final int maxConcurrent;
  final MediaToolsPort _tools;
  final AppSettingsPort _settings;
  final DownloadPipeline _pipeline;
  final RetainedDownloads _retained;
  final DownloadJobRecorder _recorder;
  final IdFactory _newId;
  final EpochMsClock _clock;

  final List<DownloadJob> _waiting = [];
  final List<String> _probingLinks = [];
  final List<LinkSubmissionFailure> _failedLinks = [];
  final Map<String, DownloadCancelToken> _running = {};
  final Set<String> _changingRetained = {};
  final StreamController<void> _changes = StreamController<void>.broadcast();
  final List<Future<void>> _inFlight = [];

  Stream<void> get changes => _changes.stream;
  int get runningCount => _running.length;

  /// Consultas de link, jobs na fila e jobs em execução.
  int get pendingWorkCount =>
      _probingLinks.length + _waiting.length + _running.length;

  /// Links enviados que ainda não viraram job.
  List<String> get probingLinks => List.unmodifiable(_probingLinks);

  List<LinkSubmissionFailure> get failedLinks =>
      List.unmodifiable(_failedLinks);

  void dismissFailedLink(String url) {
    _failedLinks.removeWhere((failure) => failure.url == url);
    _notify();
  }

  /// Sondagem antes de enfileirar: playlists viram um job por item. A falha é
  /// relançada e também fica em [failedLinks].
  Future<List<DownloadJob>> enqueue(
    String url, {
    AudioOutputFormat? audioFormat,
    int? bitrateKbps,
    MediaCategory? manualCategory,
  }) async {
    final link = url.trim();
    _failedLinks.removeWhere((failure) => failure.url == link);
    _probingLinks.add(link);
    _notify();
    try {
      return await _createJobs(link, audioFormat, bitrateKbps, manualCategory);
    } on Object catch (error) {
      _failedLinks.add(
        LinkSubmissionFailure(
          url: link,
          reason: describeUnexpectedFailure(error),
        ),
      );
      rethrow;
    } finally {
      // Só sai da consulta depois de os jobs estarem gravados.
      _probingLinks.remove(link);
      _notify();
    }
  }

  Future<List<DownloadJob>> _createJobs(
    String url,
    AudioOutputFormat? audioFormat,
    int? bitrateKbps,
    MediaCategory? manualCategory,
  ) async {
    final provider = detectDownloadSourceProvider(url);
    final settings = await _settings.loadAppSettings();
    final entries = await _probeEntries(provider, url);
    final created = <DownloadJob>[];
    for (final entry in entries) {
      final job = _newQueuedJob(
        entry,
        provider,
        audioFormat ?? settings.defaultAudioFormat,
        bitrateKbps ?? settings.defaultBitrateKbps,
        manualCategory,
      );
      await repository.insertJob(job);
      await _recorder.note(
        job.id,
        DownloadJobStage.queued,
        'Tarefa adicionada à fila.',
      );
      created.add(job);
      _waiting.add(job);
    }
    _startWaitingJobs();
    return created;
  }

  Future<void> cancel(String jobId) async {
    final token = _running[jobId];
    if (token != null) return token.cancel();
    final index = _waiting.indexWhere((job) => job.id == jobId);
    if (index == -1) return;
    _waiting.removeAt(index);
    await _recorder.cancelled(
      jobId,
      'Cancelado pelo usuário antes de iniciar.',
    );
    _notify();
  }

  /// Repete um job que manteve o vídeo, sem baixar de novo.
  Future<void> retry(String jobId) => _changeRetained(jobId, () async {
    // O estado final é gravado um instante antes de o job sair de `_running`.
    if (_running.containsKey(jobId)) return;
    final job = await _retained.reopen(jobId);
    if (job == null) return;
    _waiting.add(job);
    _startWaitingJobs();
  });

  Future<void> discardRetainedVideo(String jobId) =>
      _changeRetained(jobId, () => _retained.discard(jobId));

  // Um toque repetido, ou "apagar" durante o "tentar novamente", é ignorado.
  Future<void> _changeRetained(
    String jobId,
    Future<void> Function() action,
  ) async {
    if (!_changingRetained.add(jobId)) return;
    try {
      await action();
    } finally {
      _changingRetained.remove(jobId);
      _notify();
    }
  }

  Future<void> recoverInterruptedJobs() async {
    for (final job in await repository.listJobs()) {
      await _retained.settleAtStartup(job);
    }
    _notify();
  }

  Future<void> whenIdle() async {
    while (_inFlight.isNotEmpty) {
      await Future.wait(List.of(_inFlight));
    }
  }

  void dispose() => unawaited(_changes.close());

  Future<List<ProbedMediaEntry>> _probeEntries(
    MediaSourceProvider provider,
    String url,
  ) async {
    if (provider == MediaSourceProvider.youtube) {
      return _tools.probeYoutubeEntries(url.trim());
    }
    final fileId = extractGoogleDriveFileId(url);
    return [
      ProbedMediaEntry(
        url: url.trim(),
        title: 'Google Drive ($fileId)',
        author: 'Google Drive',
        durationSeconds: 0,
      ),
    ];
  }

  DownloadJob _newQueuedJob(
    ProbedMediaEntry entry,
    MediaSourceProvider provider,
    AudioOutputFormat format,
    int bitrate,
    MediaCategory? manualCategory,
  ) {
    final now = _clock();
    return DownloadJob(
      id: _newId('dl'),
      sourceUrl: entry.url,
      sourceProvider: provider,
      title: entry.title,
      author: entry.author,
      audioFormat: format,
      bitrateKbps: bitrate,
      manualCategory: manualCategory,
      stage: DownloadJobStage.queued,
      progressPercent: 0,
      tempVideoDeleted: false,
      statusMessage: 'Na fila aguardando processamento.',
      createdAtEpochMs: now,
      updatedAtEpochMs: now,
    );
  }

  void _startWaitingJobs() {
    while (_running.length < maxConcurrent && _waiting.isNotEmpty) {
      final job = _waiting.removeAt(0);
      final token = DownloadCancelToken();
      _running[job.id] = token;
      late final Future<void> task;
      task = _pipeline.run(job, token).whenComplete(() {
        _running.remove(job.id);
        _inFlight.remove(task);
        _notify();
        _startWaitingJobs();
      });
      _inFlight.add(task);
    }
  }

  void _notify() {
    if (!_changes.isClosed) _changes.add(null);
  }
}
