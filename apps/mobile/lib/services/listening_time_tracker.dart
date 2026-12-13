import 'dart:async';
import 'dart:developer';

import '../components/player/playback_controller.dart';
import '../domain/media/media_item.dart';
import '../domain/stats/listening_record.dart';
import 'listening_stats_port.dart';

/// Eventos mais espaçados que isto não são tempo ouvido: o app ficou parado ou
/// o player não informou posição.
const Duration listeningMaxGap = Duration(seconds: 5);

/// Quanto acumular antes de gravar; uma morte do app perde no máximo isto.
const Duration listeningFlushEvery = Duration(seconds: 15);

typedef Clock = DateTime Function();

/// Soma o tempo em que uma faixa de fato tocou (relógio, não posição: um seek
/// não conta e a velocidade do podcast não infla o total).
class ListeningTimeTracker {
  ListeningTimeTracker(
    this._playback,
    this._stats, {
    this._clock = DateTime.now,
  });

  final PlaybackController _playback;
  final ListeningStatsPort _stats;
  final Clock _clock;

  MediaItem? _track;
  DateTime? _lastTick;
  String _day = '';
  int _pendingMs = 0;
  Future<void> _lastWrite = Future<void>.value();
  final Map<String, String> _renames = {};

  void start() => _playback.addListener(_onPlaybackChanged);

  Future<void> dispose() async {
    _playback.removeListener(_onPlaybackChanged);
    await flush();
  }

  /// A sincronização trocou `id`s no banco: o que a faixa carregada ainda
  /// tiver a gravar vai para o novo.
  void adoptRenames(Map<String, String> renames) {
    for (final entry in _renames.entries.toList()) {
      _renames[entry.key] = renames[entry.value] ?? entry.value;
    }
    _renames.addAll(renames);
  }

  /// Grava o que está acumulado; chamado ao pausar, ao trocar de faixa, ao
  /// virar o dia e quando o app sai da tela.
  Future<void> flush() {
    final track = _track;
    final milliseconds = _pendingMs;
    if (track == null || milliseconds <= 0) return _lastWrite;
    _pendingMs = 0;
    final record = ListeningRecord(
      day: _day,
      mediaId: _renames[track.id] ?? track.id,
      title: track.title,
      author: track.author,
      provider: track.sourceProvider,
      category: track.category,
      listenedMs: milliseconds,
    );
    // Em série, e sem deixar uma falha escapar para o player.
    return _lastWrite = _lastWrite.then((_) => _write(record));
  }

  void _onPlaybackChanged() {
    final now = _clock();
    final today = dayKeyOf(now);
    final track = _playback.currentTrack;
    final isPlaying = _playback.isPlaying && track != null;
    final lastTick = _lastTick;
    // O intervalo desde o último evento é de quem estava tocando antes: vale
    // também para o último trecho antes de pausar, de trocar de faixa ou de
    // virar o dia.
    if (_track != null && lastTick != null) {
      _accumulate(now.difference(lastTick));
    }
    final changed = track?.id != _track?.id || today != _day || !isPlaying;
    if (_track != null && changed) unawaited(flush());
    _track = isPlaying ? track : null;
    _lastTick = isPlaying ? now : null;
    if (isPlaying) _day = today;
  }

  void _accumulate(Duration elapsed) {
    if (elapsed <= Duration.zero || elapsed > listeningMaxGap) return;
    _pendingMs += elapsed.inMilliseconds;
    if (_pendingMs >= listeningFlushEvery.inMilliseconds) unawaited(flush());
  }

  Future<void> _write(ListeningRecord record) async {
    try {
      await _stats.addListening(record);
    } on Object catch (error) {
      // Perde só esta fatia; a reprodução não pode sofrer por estatística.
      log('Tempo ouvido não gravado: $error', name: 'argy.stats');
    }
  }
}
