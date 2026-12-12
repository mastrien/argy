part of 'playback_controller.dart';

/// Mudanças que chegam por fora do player, pela sincronização.
extension PlaybackLibraryAdoption on PlaybackController {
  /// Antes de a sincronização ler o banco: a posição atual precisa estar nele.
  Future<void> flushPosition() => _flushPosition();

  /// Leva à fila os `id` trocados e o que mudou em cada faixa, antes que o
  /// player grave por cima com o que tinha.
  Future<void> adoptLibrary(
    Map<String, String> renames,
    List<MediaItem> library,
  ) async {
    final before = currentTrack;
    _queue = reconcileQueue(_queue, renames, library);
    final track = currentTrack;
    if (before == null) return _guard(() async {});
    if (track == null || track.id != (renames[before.id] ?? before.id)) {
      return _loadedTrackIsGone();
    }
    // Tocando, quem manda é o que se está ouvindo.
    final moved =
        !_isPlaying &&
        track.category == MediaCategory.podcast &&
        track.lastPositionSeconds != before.lastPositionSeconds;
    await _guard(() async {
      if (moved) {
        _positionSeconds = clampTrackPlaybackPositionSeconds(
          track,
          track.lastPositionSeconds,
        );
        await _player.seek(Duration(seconds: _positionSeconds));
      }
      _saver.beginTrack(track, _positionSeconds);
    });
  }

  // A faixa carregada saiu da biblioteca. O player ainda tem o arquivo dela:
  // tocando, passa para a próxima; parado, a fila se desfaz, para o play não
  // tocar uma coisa mostrando outra.
  Future<void> _loadedTrackIsGone() async {
    if (_isPlaying && !_queue.isEmpty) return _loadCurrentAndPlay();
    await _guard(() async {
      _queue = PlaybackQueue(shuffleEnabled: _queue.shuffleEnabled);
      _stopPlayback();
    });
  }
}
