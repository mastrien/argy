import '../domain/argy_error.dart';
import '../domain/media/media_item.dart';
import 'audio_player_port.dart';

/// Isola cargas concorrentes, contagem de geração e pausa segura para manter o
/// controlador de reprodução sincronizado com o player subjacente.
final class PlaybackAudioSession {
  PlaybackAudioSession(this._player);

  final AudioPlayerPort _player;
  int _generation = 0;
  int _loadsInProgress = 0;
  int _playIntentEpoch = 0;

  bool get isLoading => _loadsInProgress > 0;
  bool get isPlayerPlaying => _player.isPlaying;
  int get generation => _generation;

  int nextGeneration() => ++_generation;

  int nextPlayIntent() => ++_playIntentEpoch;

  Future<bool> loadAndStart(
    MediaItem track, {
    required int startAtSeconds,
    required double rate,
    bool shouldPlay = true,
    bool guardPlayIntent = false,
  }) async {
    final generation = ++_generation;
    final intent = _playIntentEpoch;
    _loadsInProgress++;
    try {
      await _player.load(
        track.filePath,
        startAt: Duration(seconds: startAtSeconds),
      );
    } on ArgyPlaybackError {
      if (generation != _generation) return false;
      rethrow;
    } finally {
      _loadsInProgress--;
    }
    if (generation != _generation) return false;
    await _player.setSpeed(rate);
    final allowPlay =
        generation == _generation &&
        shouldPlay &&
        (!guardPlayIntent || intent == _playIntentEpoch);
    if (!allowPlay) return false;
    await _player.play();
    return true;
  }

  Future<void> pauseIgnoringError() async {
    try {
      await _player.pause();
    } on ArgyError catch (_) {}
  }
}
