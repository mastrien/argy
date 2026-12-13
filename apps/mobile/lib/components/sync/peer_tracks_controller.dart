import 'package:flutter/foundation.dart';

import '../../domain/argy_error.dart';
import '../../domain/sync/peer_difference.dart';
import '../../domain/sync/sync_library.dart';
import '../../services/sync/peer_downloader.dart';
import '../shared/dispose_safe_notifier.dart';

class PeerTracksController extends ChangeNotifier with DisposeSafeNotifier {
  PeerTracksController(this._downloader);

  final PeerDownloader _downloader;

  PeerDifference? _difference;
  bool _isLoading = true;
  String? _errorMessage;
  String? _downloadingId;
  double? _progress;
  bool _isStopRequested = false;

  /// `null` enquanto o computador não foi consultado.
  PeerDifference? get difference => _difference;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String? get downloadingId => _downloadingId;

  /// De 0 a 1; `null` antes do primeiro pedaço.
  double? get progress => _progress;
  bool get isBusy => _isLoading || _downloadingId != null;

  Future<void> load() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    await _refresh();
    _isLoading = false;
    notifyListeners();
  }

  Future<void> download(String trackId) => _downloadEach([trackId]);

  Future<void> downloadAll() => _downloadEach([
    for (final track in _difference?.onlyOnComputer ?? const <SyncTrack>[])
      track.id,
  ]);

  /// Para depois da faixa que está chegando.
  void stopAfterCurrent() => _isStopRequested = true;

  Future<void> _downloadEach(List<String> trackIds) async {
    if (_downloadingId != null) return;
    _errorMessage = null;
    _isStopRequested = false;
    try {
      for (final trackId in trackIds) {
        if (_isStopRequested || isDisposed) break;
        _downloadingId = trackId;
        _progress = null;
        notifyListeners();
        if (!await _downloadOne(trackId)) break;
      }
    } finally {
      _downloadingId = null;
    }
    await _refresh();
    notifyListeners();
  }

  /// `false` se não adianta tentar as próximas.
  Future<bool> _downloadOne(String trackId) async {
    try {
      await _downloader.download(trackId, onProgress: _report);
    } on ArgyNotFoundError catch (error) {
      // Um problema só desta faixa.
      _errorMessage = error.message;
    } on ArgyInvalidInputError catch (error) {
      _errorMessage = error.message;
    } on ArgyError catch (error) {
      _errorMessage = error.message;
      return false;
    }
    return true;
  }

  void _report(int received, int total) {
    final next = total <= 0 ? null : received / total;
    // Um aviso por ponto percentual basta.
    if (next != null && next - (_progress ?? 0) < 0.01 && next < 1) return;
    _progress = next;
    notifyListeners();
  }

  Future<void> _refresh() async {
    try {
      _difference = await _downloader.compare();
    } on ArgyError catch (error) {
      _errorMessage ??= error.message;
    }
  }
}
