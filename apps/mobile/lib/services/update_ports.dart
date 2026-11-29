import '../domain/update/android_update_manifest.dart';

abstract interface class AndroidUpdateManifestSource {
  /// `null` quando ainda não existe release mobile com manifesto.
  Future<AndroidUpdateManifest?> fetchLatest();
}

typedef DownloadProgressCallback = void Function(int downloaded, int? total);

abstract interface class ApkDownloaderPort {
  /// Baixa o APK e devolve o caminho local; `ArgyUpdateError` em falha.
  Future<String> download(
    Uri url, {
    required DownloadProgressCallback onProgress,
  });

  Future<void> delete(String apkPath);
}

abstract interface class ApkChecksumPort {
  Future<String> sha256Of(String apkPath);
}

enum ApkInstallPermission { granted, needsUserAuthorization }

abstract interface class ApkInstallerPort {
  Future<ApkInstallPermission> checkInstallPermission();

  /// Abre a tela do Android onde o usuário autoriza instalar deste app.
  Future<void> openInstallPermissionSettings();

  Future<void> install(String apkPath);
}
