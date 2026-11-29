import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../domain/argy_error.dart';
import '../../domain/update/android_update_manifest.dart';
import '../../domain/update/apk_download_progress.dart';
import '../../domain/update/semantic_version.dart';
import '../../services/update_ports.dart';
import '../shared/dispose_safe_notifier.dart';

enum UpdatePhase {
  idle,
  checking,
  upToDate,
  available,
  downloading,
  verifying,
  awaitingInstallPermission,
  installing,
  error,
}

class UpdateController extends ChangeNotifier with DisposeSafeNotifier {
  UpdateController({
    required this.currentVersion,
    required this.source,
    required this.downloader,
    required this.checksum,
    required this.installer,
  });

  final String currentVersion;
  final AndroidUpdateManifestSource source;
  final ApkDownloaderPort downloader;
  final ApkChecksumPort checksum;
  final ApkInstallerPort installer;

  UpdatePhase _phase = UpdatePhase.idle;
  AndroidUpdateManifest? _manifest;
  String? _apkPath;
  String? _errorMessage;
  int _downloadedBytes = 0;
  int? _totalBytes;
  bool _isDismissed = false;

  UpdatePhase get phase => _phase;
  AndroidUpdateManifest? get manifest => _manifest;
  String? get errorMessage => _errorMessage;
  int get progressPercent =>
      computeApkDownloadPercent(_downloadedBytes, _totalBytes);

  bool get isBusy =>
      _phase == UpdatePhase.checking ||
      _phase == UpdatePhase.downloading ||
      _phase == UpdatePhase.verifying ||
      _phase == UpdatePhase.installing;

  bool get shouldShowBanner =>
      !_isDismissed &&
      const {
        UpdatePhase.available,
        UpdatePhase.downloading,
        UpdatePhase.verifying,
        UpdatePhase.awaitingInstallPermission,
        UpdatePhase.installing,
        UpdatePhase.error,
      }.contains(_phase);

  /// Silenciosa: sem rede ou sem release não aparece nada para o usuário.
  Future<void> checkOnStartup() async {
    if (isBusy) return;
    _setPhase(UpdatePhase.checking);
    try {
      await _lookUpUpdate();
    } on Exception {
      _manifest = null;
      _setPhase(UpdatePhase.idle);
    }
  }

  Future<void> checkManually() async {
    if (isBusy) return;
    _isDismissed = false;
    _setPhase(UpdatePhase.checking);
    try {
      await _lookUpUpdate(reportUpToDate: true);
    } on Exception catch (error) {
      _fail(_describe(error));
    }
  }

  Future<void> startUpdate() async {
    final manifest = _manifest;
    if (manifest == null || isBusy) return;
    _isDismissed = false;
    _errorMessage = null;
    try {
      final apkPath = await _downloadAndVerify(manifest);
      await _installWhenPermitted(apkPath);
    } on Exception catch (error) {
      _fail(_describe(error));
    }
  }

  /// Depois de o usuário autorizar a instalação nas configurações do Android.
  Future<void> continueAfterPermission() async {
    final apkPath = _apkPath;
    if (apkPath == null || isBusy) return;
    try {
      await _installWhenPermitted(apkPath);
    } on Exception catch (error) {
      _fail(_describe(error));
    }
  }

  Future<void> openInstallPermissionSettings() =>
      installer.openInstallPermissionSettings();

  Future<void> retry() => _manifest == null ? checkManually() : startUpdate();

  void dismiss() {
    _isDismissed = true;
    notifyListeners();
  }

  Future<void> _lookUpUpdate({bool reportUpToDate = false}) async {
    final latest = await source.fetchLatest();
    if (latest != null &&
        isNewerSemanticVersion(currentVersion, latest.version)) {
      _manifest = latest;
      _setPhase(UpdatePhase.available);
      return;
    }
    _manifest = null;
    _setPhase(reportUpToDate ? UpdatePhase.upToDate : UpdatePhase.idle);
  }

  Future<String> _downloadAndVerify(AndroidUpdateManifest manifest) async {
    _downloadedBytes = 0;
    _totalBytes = null;
    _setPhase(UpdatePhase.downloading);
    final apkPath = await downloader.download(
      manifest.apkUrl,
      onProgress: (downloaded, total) {
        _downloadedBytes = downloaded;
        _totalBytes = total;
        notifyListeners();
      },
    );
    _setPhase(UpdatePhase.verifying);
    final actual = (await checksum.sha256Of(apkPath)).toLowerCase();
    if (actual != manifest.sha256) {
      await downloader.delete(apkPath);
      throw const ArgyUpdateError(
        'O arquivo baixado não confere com o checksum publicado; a instalação foi cancelada.',
      );
    }
    _apkPath = apkPath;
    return apkPath;
  }

  Future<void> _installWhenPermitted(String apkPath) async {
    if (await installer.checkInstallPermission() !=
        ApkInstallPermission.granted) {
      _setPhase(UpdatePhase.awaitingInstallPermission);
      return;
    }
    _setPhase(UpdatePhase.installing);
    await installer.install(apkPath);
    _setPhase(UpdatePhase.idle);
  }

  String _describe(Exception error) =>
      error is ArgyError ? error.message : 'Falha inesperada: $error';

  void _fail(String message) {
    _errorMessage = message;
    _setPhase(UpdatePhase.error);
  }

  void _setPhase(UpdatePhase next) {
    _phase = next;
    if (next != UpdatePhase.error) _errorMessage = null;
    notifyListeners();
  }
}
