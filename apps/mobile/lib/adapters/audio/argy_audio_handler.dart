import 'package:audio_service/audio_service.dart';

import '../../components/player/playback_controller.dart';
import '../../domain/media/media_item.dart' as argy;
import '../../domain/media/media_playback_padding.dart';

const int mediaSessionRewindSeconds = -15;
const int mediaSessionFastForwardSeconds = 30;

/// Sessão de mídia do Android (notificação, tela de bloqueio, fone Bluetooth):
/// espelha o estado do [PlaybackController] e devolve os comandos a ele. O
/// reprodutor continua sendo um só; este handler não toca áudio.
class ArgyAudioHandler extends BaseAudioHandler with SeekHandler {
  ArgyAudioHandler(this._playback) {
    _playback.addListener(_publish);
    _publish();
  }

  final PlaybackController _playback;
  String? _publishedTrackId;
  List<String> _publishedQueueKeys = const [];

  void dispose() => _playback.removeListener(_publish);

  @override
  Future<void> play() async {
    if (!_playback.isPlaying) await _playback.togglePlay();
  }

  @override
  Future<void> pause() async {
    if (_playback.isPlaying) await _playback.togglePlay();
  }

  @override
  Future<void> stop() => pause();

  @override
  Future<void> skipToNext() => _playback.stepNext();

  @override
  Future<void> skipToPrevious() => _playback.stepPrevious();

  @override
  Future<void> seek(Duration position) => _playback.seekTo(position.inSeconds);

  @override
  Future<void> rewind() => _playback.skipBy(mediaSessionRewindSeconds);

  @override
  Future<void> fastForward() =>
      _playback.skipBy(mediaSessionFastForwardSeconds);

  @override
  Future<void> skipToQueueItem(int index) {
    final tracks = _playback.queue.orderedTracks;
    if (index < 0 || index >= tracks.length) return Future.value();
    return _playback.selectFromQueue(tracks[index]);
  }

  /// `skip` com `{'seconds': 15 | 30 | -15 | -30}` para clientes de mídia que
  /// queiram os quatro saltos, não só os dois da notificação.
  @override
  Future<Object?> customAction(
    String name, [
    Map<String, Object?>? extras,
  ]) async {
    if (name != 'skip') return null;
    final seconds = extras?['seconds'];
    if (seconds is int) await _playback.skipBy(seconds);
    return null;
  }

  void _publish() {
    final track = _playback.currentTrack;
    if (track == null) {
      _publishedTrackId = null;
      _publishedQueueKeys = const [];
      mediaItem.add(null);
      queue.add(const []);
      playbackState.add(PlaybackState());
      return;
    }
    _publishTrack(track);
    _publishQueue();
    playbackState.add(_stateFor());
  }

  void _publishTrack(argy.MediaItem track) {
    final published = mediaItem.value;
    final effectiveEnd = Duration(seconds: effectivePlaybackEndSeconds(track));
    final changed =
        _publishedTrackId != track.id ||
        published?.duration != effectiveEnd ||
        published?.title != track.title ||
        published?.artist != track.author;
    if (!changed) return;
    _publishedTrackId = track.id;
    mediaItem.add(_toSessionItem(track));
  }

  void _publishQueue() {
    final tracks = _playback.queue.orderedTracks;
    // Título, autor e fim efetivo entram na chave: edições republicam a fila.
    final keys = [
      for (final track in tracks)
        '${track.id}\n${track.title}\n${track.author}\n'
            '${effectivePlaybackEndSeconds(track)}',
    ];
    if (_sameKeys(keys, _publishedQueueKeys)) return;
    _publishedQueueKeys = keys;
    queue.add([for (final track in tracks) _toSessionItem(track)]);
  }

  PlaybackState _stateFor() {
    final tracks = _playback.queue.orderedTracks;
    final current = _playback.currentTrack;
    return PlaybackState(
      controls: [
        MediaControl.skipToPrevious,
        MediaControl.rewind,
        if (_playback.isPlaying) MediaControl.pause else MediaControl.play,
        MediaControl.fastForward,
        MediaControl.skipToNext,
      ],
      systemActions: const {MediaAction.seek},
      androidCompactActionIndices: const [0, 2, 4],
      processingState: _playback.errorMessage == null
          ? AudioProcessingState.ready
          : AudioProcessingState.error,
      errorMessage: _playback.errorMessage,
      playing: _playback.isPlaying,
      updatePosition: Duration(seconds: _playback.positionSeconds),
      speed: _playback.currentRate,
      queueIndex: current == null
          ? null
          : tracks.indexWhere((track) => track.id == current.id),
    );
  }

  MediaItem _toSessionItem(argy.MediaItem track) {
    final cover = track.coverArtPath;
    final isLocalFile = cover != null && !cover.startsWith('http');
    return MediaItem(
      id: track.id,
      title: track.title,
      artist: track.author,
      duration: Duration(seconds: effectivePlaybackEndSeconds(track)),
      artUri: cover == null
          ? null
          : isLocalFile
          ? Uri.file(cover)
          : Uri.tryParse(cover),
    );
  }

  bool _sameKeys(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
