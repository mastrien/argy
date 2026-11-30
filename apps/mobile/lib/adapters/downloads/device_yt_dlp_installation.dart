import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/argy_error.dart';
import '../../services/yt_dlp_update_ports.dart';
import 'method_channel_media_tools.dart';

const String ytDlpLastCheckStorageKey = 'argy.mobile.ytDlpLastCheckEpochMs';

/// O yt-dlp que a youtubedl-android extrai e executa. O lado nativo só informa
/// o caminho, depois de a biblioteca estar inicializada.
final class DeviceYtDlpInstallation implements YtDlpInstallation {
  DeviceYtDlpInstallation({
    MethodChannel? channel,
    SharedPreferencesAsync? preferences,
  }) : _channel = channel ?? const MethodChannel(mediaToolsChannelName),
       _preferences = preferences ?? SharedPreferencesAsync();

  final MethodChannel _channel;
  final SharedPreferencesAsync _preferences;

  @override
  Future<String> binaryPath() async {
    try {
      final path = await _channel.invokeMethod<String>('ytDlpPath');
      if (path != null && path.isNotEmpty) return path;
    } on PlatformException catch (error) {
      throw ArgyUpdateError('yt-dlp não localizado: ${error.message}');
    }
    throw const ArgyUpdateError('yt-dlp não localizado.');
  }

  @override
  Future<String> sha256Of(String path) => _guard(
    () async => (await sha256.bind(File(path).openRead()).first).toString(),
  );

  @override
  Future<void> replaceBinary(String stagedPath) async {
    final target = await binaryPath();
    // Mesmo diretório: o `rename` é atômico.
    await _guard(() => File(stagedPath).rename(target));
  }

  @override
  Future<void> discard(String stagedPath) => _guard(() async {
    final staged = File(stagedPath);
    if (await staged.exists()) await staged.delete();
  });

  @override
  Future<DateTime?> loadLastCheck() async {
    final epochMs = await _preferences.getInt(ytDlpLastCheckStorageKey);
    return epochMs == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(epochMs);
  }

  @override
  Future<void> saveLastCheck(DateTime moment) => _preferences.setInt(
    ytDlpLastCheckStorageKey,
    moment.millisecondsSinceEpoch,
  );

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on IOException catch (error) {
      throw ArgyUpdateError('Falha no arquivo do yt-dlp: $error');
    }
  }
}
