import 'dart:async';

import 'package:just_audio/just_audio.dart';

import '../../domain/argy_error.dart';
import '../../services/audio_player_port.dart';

bool isEffectiveAudioPlaying(PlayerState state) =>
    state.playing &&
    state.processingState != ProcessingState.completed &&
    state.processingState != ProcessingState.idle;

final class JustAudioPlayer implements AudioPlayerPort {
  JustAudioPlayer([AudioPlayer? player]) : _player = player ?? AudioPlayer();

  final AudioPlayer _player;

  @override
  bool get isPlaying => isEffectiveAudioPlaying(_player.playerState);

  @override
  Future<void> load(String filePath, {required Duration startAt}) async {
    try {
      await _player.setFilePath(filePath, initialPosition: startAt);
    } on PlayerException catch (error) {
      throw ArgyPlaybackError(
        'Não foi possível abrir o áudio: ${error.message ?? error.code}',
      );
    } on PlayerInterruptedException {
      throw const ArgyPlaybackError(
        'O carregamento do áudio foi interrompido.',
      );
    }
  }

  // O Future de `AudioPlayer.play()` só completa quando a reprodução pausa ou
  // termina; esperar por ele travaria quem chamou durante a faixa inteira.
  @override
  Future<void> play() {
    unawaited(_player.play().catchError((Object _) {}));
    return Future.value();
  }

  @override
  Future<void> pause() async {
    try {
      await _player.pause();
    } on PlayerException catch (error) {
      throw ArgyPlaybackError(
        'Não foi possível pausar o áudio: ${error.message ?? error.code}',
      );
    } on PlayerInterruptedException {
      throw const ArgyPlaybackError('A pausa do áudio foi interrompida.');
    }
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> setSpeed(double speed) => _player.setSpeed(speed);

  @override
  Stream<Duration> get positionStream => _player.positionStream;

  @override
  Stream<bool> get playingStream =>
      _player.playerStateStream.map(isEffectiveAudioPlaying).distinct();

  @override
  Stream<void> get completedStream => _player.processingStateStream.where(
    (state) => state == ProcessingState.completed,
  );

  @override
  Future<void> dispose() => _player.dispose();
}
