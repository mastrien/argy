import 'dart:async';

import 'package:argy/domain/argy_error.dart';
import 'package:argy/services/audio_player_port.dart';

class FakeAudioPlayer implements AudioPlayerPort {
  final StreamController<Duration> _position = StreamController.broadcast();
  final StreamController<bool> _playing = StreamController.broadcast();
  final StreamController<void> _completed = StreamController.broadcast();

  final List<String> loadedFiles = [];
  final List<Duration> startPositions = [];
  final List<Duration> seeks = [];
  final List<double> speeds = [];
  bool playing = false;
  int playCalls = 0;
  bool failsOnLoad = false;
  bool distinctPlayingStream = false;
  Completer<void>? loadGate;

  @override
  bool get isPlaying => playing;

  @override
  Future<void> load(String filePath, {required Duration startAt}) async {
    if (failsOnLoad) throw const ArgyPlaybackError('arquivo ausente');
    loadedFiles.add(filePath);
    startPositions.add(startAt);
    await loadGate?.future;
    if (failsOnLoad) throw const ArgyPlaybackError('carga interrompida');
  }

  @override
  Future<void> play() async {
    playCalls++;
    final changed = !playing;
    playing = true;
    if (!distinctPlayingStream || changed) _playing.add(true);
  }

  @override
  Future<void> pause() async {
    final changed = playing;
    playing = false;
    if (!distinctPlayingStream || changed) _playing.add(false);
  }

  void setPlayingSilently(bool value) => playing = value;

  @override
  Future<void> seek(Duration position) async => seeks.add(position);

  @override
  Future<void> setSpeed(double speed) async => speeds.add(speed);

  @override
  Stream<Duration> get positionStream => _position.stream;

  @override
  Stream<bool> get playingStream => _playing.stream;

  @override
  Stream<void> get completedStream => _completed.stream;

  void emitPosition(int seconds) => _position.add(Duration(seconds: seconds));

  void emitCompleted() => _completed.add(null);

  @override
  Future<void> dispose() async {
    await _position.close();
    await _playing.close();
    await _completed.close();
  }
}
