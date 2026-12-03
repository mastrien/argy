import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../domain/argy_error.dart';
import '../../domain/media/media_category.dart';
import '../../domain/media/media_item.dart';
import '../../domain/media/media_playback_padding.dart';
import '../../domain/playback/playback_queue.dart';
import '../../domain/playback/playback_queue_engine.dart';
import '../../domain/playback/podcast_playback.dart';
import '../../services/audio_player_port.dart';
import '../../services/playback_interaction_sink.dart';
import '../../services/playback_position_saver.dart';
import '../shared/dispose_safe_notifier.dart';

class PlaybackController extends ChangeNotifier with DisposeSafeNotifier {
  PlaybackController({
    required this._player,
    required this._saver,
    this._random,
    this._interactions,
  }) {
    _subscriptions = [
      _player.positionStream.listen(_onPosition),
      _player.playingStream.listen(_onPlaying),
      _player.completedStream.listen((_) => unawaited(_onCompleted())),
    ];
  }

  final AudioPlayerPort _player;
  final PlaybackPositionSaver _saver;
  final RandomSource? _random;
  final PlaybackInteractionSink? _interactions;
  late final List<StreamSubscription<Object?>> _subscriptions;

  PlaybackQueue _queue = const PlaybackQueue();
  bool _isPlaying = false;
  int _positionSeconds = 0;
  double _podcastRate = 1;
  String? _errorMessage;

  // Cada troca de faixa invalida continuações e eventos da faixa anterior.
  int _generation = 0;
  int _loadsInProgress = 0;

  // Troca de faixa em curso (próxima, anterior, fim da faixa). Reabrir no meio
  // dela a cancelaria; a edição que chega nessa janela espera o fim da troca.
  int _transitionsInProgress = 0;
  String? _reopenAfterTransitionId;

  // Cada toque em tocar/pausar; uma reabertura não desfaz uma escolha feita
  // enquanto o arquivo recarregava.
  int _playIntentEpoch = 0;
  bool _currentSessionCompleted = false;
  bool get _isLoading => _loadsInProgress > 0;
  PlaybackSnapshot get _snapshot => (
    track: currentTrack,
    completed: _currentSessionCompleted,
    positionSeconds: _positionSeconds,
    queue: _queue,
  );

  PlaybackQueue get queue => _queue;
  MediaItem? get currentTrack => _queue.currentTrack;
  bool get isPlaying => _isPlaying;
  int get positionSeconds => _positionSeconds;
  double get podcastRate => _podcastRate;
  String? get errorMessage => _errorMessage;
  double get currentRate => currentTrack == null
      ? musicPlaybackRate
      : playbackRateFor(currentTrack!.category, _podcastRate);

  Future<void> playTracks(
    List<MediaItem> tracks, {
    String? startTrackId,
    String? playlistId,
    String? playlistName,
  }) async {
    await _flushPosition();
    await _switchQueueSelection(
      startPlaybackQueue(
        tracks: tracks,
        startTrackId: startTrackId,
        shuffleEnabled: _queue.shuffleEnabled,
        activePlaylistId: playlistId,
        activePlaylistName: playlistName,
        randomSource: _random,
      ),
    );
  }

  Future<void> togglePlay() => _guard(() async {
    final track = currentTrack;
    if (track == null) return;
    _playIntentEpoch++;
    if (_isPlaying) {
      await _player.pause();
      await _flushPosition();
    } else {
      final wasCompleted = _currentSessionCompleted;
      _currentSessionCompleted = false;
      if (hasCustomPlaybackEnd(track) &&
          _positionSeconds >= effectivePlaybackEndSeconds(track)) {
        _positionSeconds = effectivePlaybackStartSeconds(track);
        await _player.seek(Duration(seconds: _positionSeconds));
      }
      if (wasCompleted) _interactions?.beginSession(track);
      await _player.play();
    }
  });

  Future<void> stepNext() => _step(QueueDirection.next, isAutoAdvance: false);

  Future<void> stepPrevious() =>
      _step(QueueDirection.previous, isAutoAdvance: false);

  Future<void> seekTo(int seconds) => _guard(() async {
    final track = currentTrack;
    if (track == null) return;
    _positionSeconds = clampTrackPlaybackPositionSeconds(track, seconds);
    await _player.seek(Duration(seconds: _positionSeconds));
    await _flushPosition();
  });

  Future<void> skipBy(int deltaSeconds) => currentTrack == null
      ? Future.value()
      : seekTo(_positionSeconds + deltaSeconds);

  Future<void> setShuffle(bool enabled) => _guard(() async {
    _queue = toggleShuffle(_queue, enabled, randomSource: _random);
  });

  Future<void> setPodcastRate(double rate) => _guard(() async {
    if (!isSupportedPodcastPlaybackRate(rate)) {
      throw const ArgyInvalidInputError('Velocidade não suportada.');
    }
    _podcastRate = rate;
    if (currentTrack != null) await _player.setSpeed(currentRate);
  });

  Future<void> enqueue(MediaItem track, QueuePlacement placement) async {
    final wasEmpty = _queue.isEmpty;
    _queue = enqueueTrack(_queue, track, placement);
    _interactions?.onTrackQueued(
      track: track,
      placement: placement,
      queue: _queue,
    );
    if (wasEmpty) {
      _interactions?.beginSession(track);
      return _loadCurrentAndPlay();
    }
    notifyListeners();
  }

  /// A fila guarda cópias das faixas: uma edição precisa chegar até elas. Se
  /// era a faixa atual, o arquivo foi trocado e o player precisa reabri-lo: ele
  /// procuraria posições do arquivo antigo, de outro tamanho de tags.
  Future<void> refreshTrack(MediaItem updated) async {
    final previous = currentTrack;
    final isCurrent = previous?.id == updated.id;
    final tagsChanged =
        previous != null &&
        (previous.title != updated.title || previous.author != updated.author);
    _queue = updateTrackInQueue(_queue, updated);
    notifyListeners();
    if (!isCurrent) return;
    if (!tagsChanged) {
      return _transitionsInProgress == 0 ? _applyLivePadding(updated) : null;
    }
    if (_transitionsInProgress == 0) return _reopenCurrentFile(updated);
    // A carga da troca pode ter começado antes de o arquivo mudar.
    _reopenAfterTransitionId = updated.id;
  }

  Future<void> _applyLivePadding(MediaItem track) {
    final adjustment = resolveLivePaddingAdjustment(
      track: track,
      currentPositionSeconds: _positionSeconds,
      isPlaying: _isPlaying,
    );
    return switch (adjustment.action) {
      TrackPaddingAction.none => Future.value(),
      TrackPaddingAction.seekToStart ||
      TrackPaddingAction.seekToEnd => seekTo(adjustment.positionSeconds),
      TrackPaddingAction.completeAtEnd => _onCompleted(fromEndPadding: true),
    };
  }

  Future<void> _finishTransition() async {
    _transitionsInProgress--;
    if (_transitionsInProgress > 0) return;
    final pendingId = _reopenAfterTransitionId;
    _reopenAfterTransitionId = null;
    final track = currentTrack;
    // Se a troca já deixou a faixa editada para trás, não há o que reabrir.
    if (pendingId != null && track != null && track.id == pendingId) {
      await _reopenCurrentFile(track);
    }
  }

  Future<void> _reopenCurrentFile(MediaItem track) => _guard(() async {
    final wasPlaying = _isPlaying;
    final intent = _playIntentEpoch;
    final generation = ++_generation;
    _positionSeconds = clampTrackPlaybackPositionSeconds(
      track,
      _positionSeconds,
    );
    _loadsInProgress++;
    try {
      await _player.load(
        track.filePath,
        startAt: Duration(seconds: _positionSeconds),
      );
    } finally {
      _loadsInProgress--;
    }
    if (generation != _generation) return;
    await _player.setSpeed(currentRate);
    if (wasPlaying && intent == _playIntentEpoch) await _player.play();
  });

  Future<void> removeFromQueue(MediaItem track) async {
    final before = _snapshot;
    final wasInQueue = _queue.tracks.any((item) => item.id == track.id);
    final wasCurrent = before.track?.id == track.id;
    if (wasCurrent) await _flushPosition();
    _queue = removeTrackFromQueue(_queue, track.id);
    _interactions.recordRemoval(
      track: track,
      wasInQueue: wasInQueue,
      wasCurrent: wasCurrent,
      before: before,
      nextQueue: _queue,
    );
    if (!wasCurrent) return notifyListeners();
    if (_queue.isEmpty) return _stopPlayback();
    await _loadCurrentAndPlay();
  }

  Future<void> selectFromQueue(MediaItem track) async {
    await _flushPosition();
    await _switchQueueSelection(selectQueuedTrack(_queue, track.id));
  }

  Future<void> _switchQueueSelection(PlaybackQueue nextQueue) async {
    final before = _snapshot;
    _queue = nextQueue;
    _interactions.recordSelectionSwitch(before: before, nextQueue: _queue);
    await _loadCurrentAndPlay();
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }

  Future<void> _step(
    QueueDirection direction, {
    required bool isAutoAdvance,
  }) async {
    final canStep = direction == QueueDirection.next
        ? _queue.canStepForward
        : _queue.canStepBackward;
    if (!canStep) return;
    _transitionsInProgress++;
    try {
      final generation = ++_generation;
      final before = _snapshot;
      await _flushPosition();
      if (generation != _generation) return;
      _queue = stepQueue(_queue, direction);
      _interactions.recordStep(
        direction: direction,
        isAutoAdvance: isAutoAdvance,
        before: before,
        nextQueue: _queue,
      );
      await _loadCurrentAndPlay();
    } finally {
      await _finishTransition();
    }
  }

  Future<void> _loadCurrentAndPlay() => _guard(() async {
    final generation = ++_generation;
    final track = currentTrack;
    if (track == null) return _stopPlayback();
    _currentSessionCompleted = false;
    final resume = resolveInitialResumeSeconds(track);
    _positionSeconds = resume;
    _saver.beginTrack(track, resume);
    _loadsInProgress++;
    try {
      await _player.load(track.filePath, startAt: Duration(seconds: resume));
    } finally {
      _loadsInProgress--;
    }
    if (generation != _generation) return;
    await _player.setSpeed(currentRate);
    await _player.play();
  });

  void _stopPlayback() {
    _isPlaying = false;
    _currentSessionCompleted = false;
    _positionSeconds = 0;
    notifyListeners();
  }

  void _onPosition(Duration position) {
    final track = currentTrack;
    if (track == null || _isLoading) return;
    final seconds = position.inSeconds;
    if (_isPlaying &&
        !_currentSessionCompleted &&
        hasCustomPlaybackEnd(track) &&
        seconds >= effectivePlaybackEndSeconds(track)) {
      _currentSessionCompleted = true;
      _positionSeconds = effectivePlaybackEndSeconds(track);
      notifyListeners();
      unawaited(_onCompleted(fromEndPadding: true));
      return;
    }
    _positionSeconds = seconds;
    notifyListeners();
    if (_isPlaying) {
      unawaited(_persist(track, _saver.saveIfDue(track, _positionSeconds)));
    }
  }

  void _onPlaying(bool playing) {
    if (_isPlaying == playing) return;
    _isPlaying = playing;
    notifyListeners();
  }

  Future<void> _onCompleted({bool fromEndPadding = false}) async {
    final track = currentTrack;
    if (track == null || _isLoading) return;
    if (!fromEndPadding && _currentSessionCompleted) return;
    _currentSessionCompleted = true;
    final generation = ++_generation;
    final endSeconds = effectivePlaybackEndSeconds(track);
    final completionPosition = endSeconds > 0 ? endSeconds : _positionSeconds;
    _transitionsInProgress++;
    try {
      if (track.category == MediaCategory.podcast) {
        await _persist(track, _saver.saveNow(track, completionPosition));
      }
      if (generation != _generation) return;
      _interactions.recordCompleted(
        track: track,
        positionSeconds: completionPosition,
        queue: _queue,
      );
      if (_queue.canStepForward) {
        return await _step(QueueDirection.next, isAutoAdvance: true);
      }
      if (fromEndPadding) await _pauseIgnoringError();
      _isPlaying = false;
      notifyListeners();
    } finally {
      await _finishTransition();
    }
  }

  Future<void> _pauseIgnoringError() async {
    try {
      await _player.pause();
    } on ArgyError catch (_) {}
  }

  Future<void> _flushPosition() async {
    final track = currentTrack;
    if (track == null) return;
    await _persist(track, _saver.saveNow(track, _positionSeconds));
  }

  Future<void> _persist(MediaItem track, Future<MediaItem?> saving) async {
    final saved = await saving;
    if (saved != null) _queue = updateTrackInQueue(_queue, saved);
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
