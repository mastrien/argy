import 'package:flutter/foundation.dart';

import '../../domain/argy_error.dart';
import '../../domain/stats/listening_summary.dart';
import '../../services/listening_stats_port.dart';
import '../shared/dispose_safe_notifier.dart';

class ListeningStatsController extends ChangeNotifier with DisposeSafeNotifier {
  ListeningStatsController(this._stats, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final ListeningStatsPort _stats;
  final DateTime Function() _clock;

  StatsRange _range = StatsRange.week;
  ListeningSummary? _summary;
  String? _errorMessage;
  bool _isLoading = true;
  // Respostas fora de ordem (troca rápida de período) não podem sobrescrever.
  int _requestCounter = 0;

  StatsRange get range => _range;
  ListeningSummary? get summary => _summary;
  String? get errorMessage => _errorMessage;
  bool get isLoading => _isLoading;

  Future<void> load() => _reload();

  Future<void> selectRange(StatsRange range) {
    _range = range;
    return _reload();
  }

  Future<void> clearHistory() async {
    try {
      await _stats.clear();
    } on ArgyError catch (error) {
      _errorMessage = error.message;
      notifyListeners();
      return;
    }
    await _reload();
  }

  Future<void> _reload() async {
    final request = ++_requestCounter;
    final range = _range;
    _isLoading = true;
    notifyListeners();
    final now = _clock();
    try {
      final records = await _stats.listFrom(range.firstDayKey(now));
      if (request != _requestCounter) return;
      _summary = summarizeListening(records, range, now);
      _errorMessage = null;
    } on ArgyError catch (error) {
      if (request != _requestCounter) return;
      _errorMessage = error.message;
    }
    _isLoading = false;
    notifyListeners();
  }
}
