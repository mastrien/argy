import 'package:flutter/foundation.dart';

import '../../domain/appearance/argy_accent_color.dart';
import '../../domain/appearance/appearance_preferences.dart';
import '../../domain/argy_error.dart';
import '../../services/appearance_preferences_port.dart';

class AppearanceController extends ChangeNotifier {
  AppearanceController(this._port);

  final AppearancePreferencesPort _port;
  AppearancePreferences _preferences = const AppearancePreferences();
  String? _errorMessage;
  Future<void> _pendingSave = Future<void>.value();

  AppearancePreferences get preferences => _preferences;
  String? get errorMessage => _errorMessage;

  Future<void> restore() async {
    try {
      _preferences = await _port.loadAppearancePreferences();
      _errorMessage = null;
    } on ArgyPersistenceError catch (error) {
      _errorMessage = error.message;
    }
    notifyListeners();
  }

  Future<void> selectAccentColor(ArgyAccentColor accent) =>
      _apply(_preferences.copyWith(accentColor: accent));

  Future<void> selectThemeMode(ArgyThemeMode themeMode) =>
      _apply(_preferences.copyWith(themeMode: themeMode));

  // A tela muda antes da escrita; as escritas são encadeadas para que a
  // última escolha seja sempre a última gravada.
  Future<void> _apply(AppearancePreferences next) {
    if (next == _preferences) return _pendingSave;
    _preferences = next;
    notifyListeners();
    return _pendingSave = _pendingSave.then((_) => _save(next));
  }

  Future<void> _save(AppearancePreferences next) async {
    try {
      await _port.saveAppearancePreferences(next);
      _setError(null);
    } on ArgyPersistenceError catch (error) {
      _setError(error.message);
    }
  }

  void _setError(String? message) {
    if (_errorMessage == message) return;
    _errorMessage = message;
    notifyListeners();
  }
}
