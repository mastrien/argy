import '../domain/argy_error.dart';
import '../domain/media/media_category.dart';
import '../domain/media/media_item.dart';
import '../domain/playback/podcast_playback.dart';
import 'media_library_port.dart';

const int playbackPositionSaveIntervalSeconds = 5;

/// Grava a posição só de podcasts (música não retoma): a cada 5 s tocando e,
/// de imediato, em pausa, troca de faixa, seek e salto.
class PlaybackPositionSaver {
  PlaybackPositionSaver(this._library);

  final MediaLibraryPort _library;
  String? _lastSavedMediaId;
  int _lastSavedSeconds = 0;

  /// Marca o ponto de partida de uma faixa recém-carregada, para o primeiro
  /// intervalo de 5 s contar a partir dele.
  void beginTrack(MediaItem track, int startSeconds) {
    _lastSavedMediaId = track.id;
    _lastSavedSeconds = startSeconds;
  }

  /// Chamado a cada atualização de posição enquanto toca.
  Future<MediaItem?> saveIfDue(MediaItem track, int positionSeconds) async {
    if (track.category != MediaCategory.podcast) return null;
    final sameTrack = _lastSavedMediaId == track.id;
    final elapsed = (positionSeconds - _lastSavedSeconds).abs();
    if (sameTrack && elapsed < playbackPositionSaveIntervalSeconds) return null;
    return saveNow(track, positionSeconds);
  }

  /// Devolve a faixa atualizada, ou `null` quando não se aplica ou falhou:
  /// uma posição que não gravou não pode interromper a reprodução.
  Future<MediaItem?> saveNow(MediaItem track, int positionSeconds) async {
    if (track.category != MediaCategory.podcast) return null;
    try {
      final saved = await _library.updatePlaybackPosition(
        track.id,
        clampPlaybackPositionSeconds(positionSeconds, track.durationSeconds),
      );
      _lastSavedMediaId = track.id;
      _lastSavedSeconds = saved.lastPositionSeconds;
      return saved;
    } on ArgyError {
      return null;
    }
  }
}
