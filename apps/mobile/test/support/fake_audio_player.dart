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
  Completer<void>? loadGate;

  @override
  Future<void> load(String filePath, {required Duration startAt}) async {
    if (failsOnLoad) throw const ArgyPlaybackError('arquivo ausente');
    loadedFiles.add(filePath);
    startPositions.add(startAt);
    await loadGate?.future;
  }

  @override
  Future<void> play() async {
    playCalls++;
    playing = true;
    _playing.add(true);
  }

  @override
  Future<void> pause() async {
    playing = false;
    _playing.add(false);
  }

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
