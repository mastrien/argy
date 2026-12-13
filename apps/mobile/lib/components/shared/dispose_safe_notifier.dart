import 'package:flutter/foundation.dart';

/// Operações assíncronas de banco podem terminar depois que a tela saiu
/// (a troca de aba descarta a seção); notificar um controller descartado
/// lançaria erro.
mixin DisposeSafeNotifier on ChangeNotifier {
  bool _isDisposed = false;

  bool get isDisposed => _isDisposed;

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (_isDisposed) return;
    super.notifyListeners();
  }
}
