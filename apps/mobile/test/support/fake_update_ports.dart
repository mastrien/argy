import 'dart:async';

import 'package:argy/components/update/update_controller.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/update/android_update_manifest.dart';
import 'package:argy/services/update_ports.dart';

const String goodSha256 =
    'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';

AndroidUpdateManifest sampleManifest({
  String version = '0.2.0',
  String sha256 = goodSha256,
}) => AndroidUpdateManifest(
  version: version,
  apkUrl: Uri.parse(
    'https://github.com/mastrien/argy/releases/download/x/argy.apk',
  ),
  sha256: sha256,
  notes: 'Novidades',
);

class FakeUpdateSource implements AndroidUpdateManifestSource {
  AndroidUpdateManifest? manifest;
  Object? error;
  int calls = 0;

  @override
  Future<AndroidUpdateManifest?> fetchLatest() async {
    calls++;
    if (error case final Object failure) throw failure;
    return manifest;
  }
}

class FakeApkDownloader implements ApkDownloaderPort {
  Object? error;
  Completer<void>? gate;
  final List<String> deleted = [];
  int downloads = 0;
  List<(int, int?)> progress = const [(50, 100), (100, 100)];

  @override
  Future<String> download(
    Uri url, {
    required DownloadProgressCallback onProgress,
  }) async {
    downloads++;
    for (final (downloaded, total) in progress) {
      onProgress(downloaded, total);
    }
    await gate?.future;
    if (error case final Object failure) throw failure;
    return '/cache/argy-update.apk';
  }

  @override
  Future<void> delete(String apkPath) async => deleted.add(apkPath);
}

class FakeChecksum implements ApkChecksumPort {
  String digest = goodSha256;
  Completer<void>? gate;
  int calls = 0;

  @override
  Future<String> sha256Of(String apkPath) async {
    calls++;
    await gate?.future;
    return digest;
  }
}

class FakeInstaller implements ApkInstallerPort {
  ApkInstallPermission permission = ApkInstallPermission.granted;
  final List<String> installed = [];
  int settingsOpened = 0;
  Object? installError;
  Completer<void>? installGate;

  @override
  Future<ApkInstallPermission> checkInstallPermission() async => permission;

  @override
  Future<void> openInstallPermissionSettings() async => settingsOpened++;

  @override
  Future<void> install(String apkPath) async {
    await installGate?.future;
    if (installError case final Object failure) throw failure;
    installed.add(apkPath);
  }
}

class UpdateRig {
  UpdateRig({String currentVersion = '0.1.0'}) {
    controller = UpdateController(
      currentVersion: currentVersion,
      source: source,
      downloader: downloader,
      checksum: checksum,
      installer: installer,
    );
  }

  final FakeUpdateSource source = FakeUpdateSource();
  final FakeApkDownloader downloader = FakeApkDownloader();
  final FakeChecksum checksum = FakeChecksum();
  final FakeInstaller installer = FakeInstaller();
  late final UpdateController controller;
}

ArgyUpdateError updateFailure(String message) => ArgyUpdateError(message);
