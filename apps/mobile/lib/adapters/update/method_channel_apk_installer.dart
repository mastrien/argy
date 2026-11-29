import 'package:flutter/services.dart';

import '../../domain/argy_error.dart';
import '../../services/update_ports.dart';

const String apkInstallerChannelName = 'dev.argy.mobile/apk_installer';

/// Contrato com o lado nativo (`MainActivity`):
///   canRequestPackageInstalls -> bool
///   openInstallPermissionSettings -> abre ACTION_MANAGE_UNKNOWN_APP_SOURCES
///   installApk(path) -> FileProvider + ACTION_VIEW do instalador de pacotes
final class MethodChannelApkInstaller implements ApkInstallerPort {
  MethodChannelApkInstaller([MethodChannel? channel])
    : _channel = channel ?? const MethodChannel(apkInstallerChannelName);

  final MethodChannel _channel;

  @override
  Future<ApkInstallPermission> checkInstallPermission() async {
    final allowed = await _invoke<bool>('canRequestPackageInstalls');
    return allowed == true
        ? ApkInstallPermission.granted
        : ApkInstallPermission.needsUserAuthorization;
  }

  @override
  Future<void> openInstallPermissionSettings() =>
      _invoke<void>('openInstallPermissionSettings');

  @override
  Future<void> install(String apkPath) =>
      _invoke<void>('installApk', {'path': apkPath});

  Future<T?> _invoke<T>(
    String method, [
    Map<String, Object?>? arguments,
  ]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException catch (error) {
      throw ArgyUpdateError(
        'Falha no instalador do Android: ${error.message ?? error.code}',
      );
    } on MissingPluginException {
      throw const ArgyUpdateError('O instalador de APK não está disponível.');
    }
  }
}
