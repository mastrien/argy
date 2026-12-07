/// Reprodutor de áudio (no Android, `just_audio`). Falhas de carga ou
/// reprodução são lançadas como `ArgyPlaybackError`.
abstract interface class AudioPlayerPort {
  /// Carrega o arquivo já posicionado em `startAt`; não começa a tocar.
  Future<void> load(String filePath, {required Duration startAt});

  Future<void> play();

  Future<void> pause();

  Future<void> seek(Duration position);

  Future<void> setSpeed(double speed);

  Stream<Duration> get positionStream;

  Stream<bool> get playingStream;

  /// Emite quando a faixa carregada termina.
  Stream<void> get completedStream;

  bool get isPlaying;

  Future<void> dispose();
}
