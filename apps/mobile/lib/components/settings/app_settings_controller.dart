import 'package:flutter/foundation.dart';

import '../../domain/argy_error.dart';
import '../../domain/media/audio_output_format.dart';
import '../../domain/settings/app_settings.dart';
import '../../services/app_settings_port.dart';
import '../shared/dispose_safe_notifier.dart';

class AppSettingsController extends ChangeNotifier with DisposeSafeNotifier {
  AppSettingsController(this._port);

  final AppSettingsPort _port;
  AppSettings _settings = const AppSettings.initial();
  String? _errorMessage;

  AppSettings get settings => _settings;
  String? get errorMessage => _errorMessage;

  Future<void> load() => _guard(() async {
    _settings = await _port.loadAppSettings();
  });

  Future<void> selectFormat(AudioOutputFormat format) =>
      _save(_settings.copyWith(defaultAudioFormat: format));

  Future<void> selectBitrate(int bitrateKbps) =>
      _save(_settings.copyWith(defaultBitrateKbps: bitrateKbps));

  Future<void> saveOutputDirectory(String directory) =>
      _save(_settings.copyWith(outputDirectory: directory));

  Future<void> _save(AppSettings next) => _guard(() async {
    _settings = await _port.saveAppSettings(next);
  });

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
      _errorMessage = null;
    } on ArgyError catch (error) {
      _errorMessage = error.message;
    }
    notifyListeners();
  }
}
