import 'package:flutter/foundation.dart';

import '../../domain/argy_error.dart';
import '../../domain/sync/sync_pairing.dart';
import '../../services/sync/sync_connection.dart';
import '../shared/dispose_safe_notifier.dart';

class SyncController extends ChangeNotifier with DisposeSafeNotifier {
  SyncController(this._connection);

  final SyncConnection _connection;

  SyncPairing? _pairing;
  bool _isBusy = true;
  bool _isReachable = false;
  String? _errorMessage;

  SyncPairing? get pairing => _pairing;
  bool get isBusy => _isBusy;

  /// O computador respondeu na última conferência.
  bool get isReachable => _isReachable;
  String? get errorMessage => _errorMessage;

  Future<void> load() => _run(() async {
    _pairing = await _connection.savedPairing();
    if (_pairing != null) await _reconnect();
  });

  Future<void> check() => _run(_reconnect);

  Future<void> pair(String qrText) => _run(() async {
    _pairing = await _connection.pair(qrText);
    _isReachable = true;
  });

  Future<void> unpair() => _run(() async {
    await _connection.unpair();
    _pairing = null;
    _isReachable = false;
  });

  Future<void> _reconnect() async {
    _isReachable = false;
    _pairing = await _connection.reconnect();
    _isReachable = true;
  }

  Future<void> _run(Future<void> Function() action) async {
    _isBusy = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await action();
    } on ArgyError catch (error) {
      _errorMessage = error.message;
    }
    _isBusy = false;
    notifyListeners();
  }
}
