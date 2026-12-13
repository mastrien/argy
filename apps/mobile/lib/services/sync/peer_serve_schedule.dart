import 'dart:async';
import 'dart:developer';

import '../../domain/argy_error.dart';

/// De quanto em quanto tempo perguntar ao computador, com o app aberto.
const Duration peerServeInterval = Duration(seconds: 30);

/// Atende o computador enquanto o app está na tela.
class PeerServeSchedule {
  PeerServeSchedule(this._serve, {required this.interval});

  final Future<void> Function() _serve;
  final Duration interval;
  Timer? _timer;

  void resume() {
    if (_timer != null) return;
    _timer = Timer.periodic(interval, (_) => unawaited(_tick()));
    unawaited(_tick());
  }

  void pause() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _tick() async {
    try {
      await _serve();
    } on ArgyError catch (error) {
      // Fora de casa o computador não responde; tenta de novo depois.
      log('Pedidos do computador não atendidos: $error', name: 'argy.sync');
    }
  }
}
