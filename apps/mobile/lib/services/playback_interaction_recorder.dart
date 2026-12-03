import 'dart:async';
import 'dart:developer';

import '../components/player/playback_controller.dart';
import '../domain/media/media_item.dart';
import '../domain/media/media_playback_padding.dart';
import '../domain/playback/playback_interaction_event.dart';
import '../domain/playback/playback_queue.dart';
import '../domain/playback/playback_queue_engine.dart';
import 'listening_time_tracker.dart';
import 'playback_interaction_port.dart';
import 'playback_interaction_sink.dart';

/// Captura sinais de interação e tempo efetivo de escuta por sessão da faixa
/// para uso futuro em recomendação com decaimento temporal.
class PlaybackInteractionRecorder implements PlaybackInteractionSink {
  PlaybackInteractionRecorder(this._store, {this._clock = DateTime.now});

  final PlaybackInteractionPort _store;
  final Clock _clock;

  PlaybackController? _playback;
  String? _activeTrackId;
  DateTime? _lastTick;
  int _sessionListenedMs = 0;
  String? _sessionPreviousMediaId;
  String? _lastMediaId;
  Future<void> _lastWrite = Future<void>.value();

  Future<void> get pendingWrites => _lastWrite;

  void attach(PlaybackController playback) {
    if (_playback == playback) return;
    _playback?.removeListener(_onPlaybackChanged);
    _playback = playback;
    playback.addListener(_onPlaybackChanged);
  }

  Future<void> dispose() async {
    _playback?.removeListener(_onPlaybackChanged);
    _playback = null;
    await _lastWrite;
  }

  @override
  void beginSession(MediaItem track, {String? previousMediaId}) {
    final candidate = previousMediaId ?? (_activeTrackId ?? _lastMediaId);
    if (candidate != track.id) {
      _sessionPreviousMediaId = candidate;
    } else if (_sessionPreviousMediaId == track.id) {
      _sessionPreviousMediaId = null;
    }
    _activeTrackId = track.id;
    _lastMediaId = track.id;
    _sessionListenedMs = 0;
    _lastTick = null;
  }

  @override
  void onTrackStarted({
    required MediaItem track,
    required PlaybackInteractionType type,
    required PlaybackQueue queue,
    String? previousMediaId,
  }) {
    beginSession(track, previousMediaId: previousMediaId);
    _enqueueEvent(
      track: track,
      type: type,
      positionSeconds: 0,
      listenedMs: 0,
      completionRatio: 0,
      queue: queue,
      previousMediaId: _sessionPreviousMediaId,
    );
  }

  @override
  void onTrackQueued({
    required MediaItem track,
    required QueuePlacement placement,
    required PlaybackQueue queue,
  }) {
    final type = placement == QueuePlacement.next
        ? PlaybackInteractionType.queuedPlayNext
        : PlaybackInteractionType.queuedEnd;
    _enqueueEvent(
      track: track,
      type: type,
      positionSeconds: 0,
      listenedMs: 0,
      completionRatio: 0,
      queue: queue,
      previousMediaId: _activeTrackId ?? _lastMediaId,
    );
  }

  @override
  void onTrackEnded({
    required MediaItem track,
    required PlaybackInteractionType type,
    required int positionSeconds,
    required PlaybackQueue queue,
    bool resetSession = true,
  }) {
    final now = _clock();
    var listenedMs = 0;
    final currentContextId = _activeTrackId ?? _lastMediaId;
    final previousMediaId = resetSession || currentContextId == track.id
        ? (_sessionPreviousMediaId == track.id ? null : _sessionPreviousMediaId)
        : currentContextId;
    if (resetSession) {
      if (_activeTrackId == track.id && _lastTick != null) {
        _accumulate(now.difference(_lastTick!));
      }
      listenedMs = _activeTrackId == track.id ? _sessionListenedMs : 0;
      _activeTrackId = null;
      _lastTick = null;
      _sessionListenedMs = 0;
      _lastMediaId = track.id;
    }
    final ratio = resetSession
        ? computePlaybackCompletionRatio(
            positionSeconds: positionSeconds,
            durationSeconds: track.durationSeconds,
            startSeconds: effectivePlaybackStartSeconds(track),
            endSeconds: effectivePlaybackEndSeconds(track),
          )
        : 0.0;
    _enqueueEvent(
      track: track,
      type: type,
      positionSeconds: resetSession ? positionSeconds : 0,
      listenedMs: listenedMs,
      completionRatio: ratio,
      queue: queue,
      previousMediaId: previousMediaId,
      now: now,
    );
  }

  void _onPlaybackChanged() {
    final playback = _playback;
    if (playback == null) return;
    final now = _clock();
    final track = playback.currentTrack;
    final isPlaying = playback.isPlaying && track != null;
    if (_activeTrackId != null && _lastTick != null) {
      _accumulate(now.difference(_lastTick!));
    }
    if (isPlaying) {
      if (_activeTrackId != track.id) {
        _activeTrackId = track.id;
        _sessionListenedMs = 0;
      }
      _lastTick = now;
    } else {
      _lastTick = null;
    }
  }

  void _accumulate(Duration elapsed) {
    if (elapsed <= Duration.zero || elapsed > listeningMaxGap) return;
    _sessionListenedMs += elapsed.inMilliseconds;
  }

  void _enqueueEvent({
    required MediaItem track,
    required PlaybackInteractionType type,
    required int positionSeconds,
    required int listenedMs,
    required double completionRatio,
    required PlaybackQueue queue,
    required String? previousMediaId,
    DateTime? now,
  }) {
    final instant = now ?? _clock();
    final event = PlaybackInteractionEvent(
      occurredAtEpochMs: instant.toUtc().millisecondsSinceEpoch,
      localHour: instant.hour,
      localWeekday: instant.weekday,
      eventType: type,
      mediaId: track.id,
      title: track.title,
      author: track.author,
      sourceProvider: track.sourceProvider,
      category: track.category,
      durationSeconds: track.durationSeconds,
      positionSeconds: positionSeconds,
      listenedMs: listenedMs,
      completionRatio: completionRatio,
      shuffleEnabled: queue.shuffleEnabled,
      playlistId: queue.activePlaylistId,
      playlistName: queue.activePlaylistName,
      previousMediaId: previousMediaId,
    );
    _lastWrite = _lastWrite.then((_) => _write(event));
  }

  Future<void> _write(PlaybackInteractionEvent event) async {
    try {
      await _store.recordEvent(event);
    } on Object catch (error) {
      // Interação é telemetria: nunca pode interromper a reprodução.
      log(
        'Evento de reprodução não gravado: $error',
        name: 'argy.interactions',
      );
    }
  }
}
