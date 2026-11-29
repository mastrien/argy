import 'dart:async';

import 'package:argy/domain/appearance/appearance_preferences.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:argy/services/appearance_preferences_port.dart';

class InMemoryAppearanceAdapter implements AppearancePreferencesPort {
  InMemoryAppearanceAdapter([this.stored = const AppearancePreferences()]);

  AppearancePreferences stored;
  bool failsOnLoad = false;
  bool failsOnSave = false;

  /// Cada escrita espera o próximo item, para controlar a ordem de conclusão.
  final List<Completer<void>> saveGates = [];
  final List<AppearancePreferences> startedSaves = [];

  @override
  Future<AppearancePreferences> loadAppearancePreferences() async {
    if (failsOnLoad) throw const ArgyPersistenceError('leitura indisponível');
    return stored;
  }

  @override
  Future<void> saveAppearancePreferences(
    AppearancePreferences preferences,
  ) async {
    final index = startedSaves.length;
    startedSaves.add(preferences);
    if (index < saveGates.length) await saveGates[index].future;
    if (failsOnSave) throw const ArgyPersistenceError('disco cheio');
    stored = preferences;
  }
}
