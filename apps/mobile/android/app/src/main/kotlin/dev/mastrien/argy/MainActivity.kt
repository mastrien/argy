package dev.mastrien.argy

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import com.ryanheise.audioservice.AudioServiceActivity
import dev.mastrien.argy.downloads.DownloadKeepAliveChannel
import io.flutter.embedding.engine.FlutterEngine
import dev.mastrien.argy.tools.NativeMediaToolsBridge
import io.flutter.plugin.common.MethodChannel
import java.io.File

// AudioServiceActivity compartilha o FlutterEngine com o serviço de mídia do audio_service.
class MainActivity : AudioServiceActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        NativeMediaToolsBridge.attach(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        DownloadKeepAliveChannel.attach(this, flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, APK_INSTALLER_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "canRequestPackageInstalls" -> result.success(canInstallPackages())
                    "openInstallPermissionSettings" -> {
                        openInstallPermissionSettings()
                        result.success(null)
                    }
                    "installApk" -> installApk(call.argument<String>("path"), result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun canInstallPackages(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.O || packageManager.canRequestPackageInstalls()

    private fun openInstallPermissionSettings() {
        val intent = Intent(
            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
            Uri.parse("package:$packageName"),
        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        startActivity(intent)
    }

    private fun installApk(path: String?, result: MethodChannel.Result) {
        val apk = path?.let { File(it) }
        if (apk == null || !isInsideUpdatesDirectory(apk) || !apk.isFile) {
            result.error("invalid_apk", "APK fora da pasta de atualizações.", null)
            return
        }
        val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", apk)
        val intent = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, APK_MIME_TYPE)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        startActivity(intent)
        result.success(null)
    }

    // Só instala o que o próprio app baixou: nunca um caminho arbitrário do canal.
    private fun isInsideUpdatesDirectory(file: File): Boolean {
        val updates = File(cacheDir, UPDATES_DIRECTORY).canonicalFile
        return file.canonicalFile.parentFile == updates
    }

    private companion object {
        const val APK_INSTALLER_CHANNEL = "dev.argy.mobile/apk_installer"
        const val APK_MIME_TYPE = "application/vnd.android.package-archive"
        const val UPDATES_DIRECTORY = "argy_updates"
    }
}
