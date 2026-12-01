import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../domain/argy_error.dart';
import '../../domain/downloads/download_job.dart';
import '../../domain/downloads/link_submission_failure.dart';
import '../../services/download_job_repository_port.dart';
import '../../services/download_queue.dart';
import '../shared/dispose_safe_notifier.dart';

class DownloadsController extends ChangeNotifier with DisposeSafeNotifier {
  DownloadsController(this._queue) {
    _subscription = _queue.changes.listen((_) => unawaited(refresh()));
  }

  final DownloadQueue _queue;
  late final StreamSubscription<void> _subscription;

  List<DownloadJob> _jobs = const [];
  final Map<String, List<DownloadAuditEvent>> _eventsByJob = {};
  final Set<String> _expanded = {};
  String? _errorMessage;
  bool _isEnqueuing = false;

  List<DownloadJob> get jobs => _jobs;
  String? get errorMessage => _errorMessage;
  List<LinkSubmissionFailure> get failedLinks => _queue.failedLinks;
  bool get isEnqueuing => _isEnqueuing || _queue.probingLinks.isNotEmpty;
  List<String> get probingLinks => _queue.probingLinks;

  void dismissFailedLink(String url) => _queue.dismissFailedLink(url);
  bool isExpanded(String jobId) => _expanded.contains(jobId);
  List<DownloadAuditEvent> eventsFor(String jobId) =>
      _eventsByJob[jobId] ?? const [];

  DownloadJobRepositoryPort get _repository => _queue.repository;

  Future<void> refresh() => _guard(() async {
    _jobs = await _repository.listJobs();
    for (final jobId in _expanded) {
      _eventsByJob[jobId] = await _repository.listEvents(jobId);
    }
  });

  /// Devolve `true` quando o link virou ao menos um job. A falha aparece em
  /// [failedLinks].
  Future<bool> addUrl(String url) async {
    _isEnqueuing = true;
    notifyListeners();
    try {
      await _queue.enqueue(url);
      return true;
    } on Object {
      return false;
    } finally {
      _isEnqueuing = false;
      await refresh();
    }
  }

  Future<void> cancel(DownloadJob job) => _guard(() => _queue.cancel(job.id));

  Future<void> retry(DownloadJob job) => _guard(() => _queue.retry(job.id));

  Future<void> discardVideo(DownloadJob job) =>
      _guard(() => _queue.discardRetainedVideo(job.id));

  Future<void> toggleHistory(DownloadJob job) => _guard(() async {
    if (_expanded.remove(job.id)) return;
    _expanded.add(job.id);
    _eventsByJob[job.id] = await _repository.listEvents(job.id);
  });

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    super.dispose();
  }

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
      _errorMessage = null;
    } on ArgyError catch (error) {
      _errorMessage = error.message;
    }
    notifyListeners();
  }
}
