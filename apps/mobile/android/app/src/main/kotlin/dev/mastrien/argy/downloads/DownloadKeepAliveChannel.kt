package dev.mastrien.argy.downloads

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.lang.ref.WeakReference

/** Ponte entre o `MethodChannelDownloadKeepAlive` (Dart) e o [DownloadForegroundService]. */
object DownloadKeepAliveChannel {
    private const val CHANNEL = "dev.argy.mobile/download_keep_alive"
    private const val PERMISSION_REQUEST_CODE = 4101
    private var askedForNotifications = false

    fun attach(activity: Activity, messenger: BinaryMessenger) {
        // O engine sobrevive à activity: o serviço usa o contexto da aplicação.
        val context = activity.applicationContext
        val screen = WeakReference(activity)
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "hold" -> {
                        askForNotifications(screen.get())
                        hold(context, call.argument<String>("title"), call.argument<String>("text"))
                    }
                    "release" -> release(context)
                    else -> return@setMethodCallHandler result.notImplemented()
                }
                result.success(null)
            } catch (error: RuntimeException) {
                // O Android 12+ recusa iniciar o serviço com o app em segundo plano.
                result.error("keep_alive_failed", error.message ?: error.javaClass.simpleName, null)
            }
        }
    }

    private fun hold(context: Context, title: String?, text: String?) {
        // Antes do serviço: vale mesmo se o Android recusar o início dele.
        FlutterEngineKeeper.keep(context)
        val intent = Intent(context, DownloadForegroundService::class.java)
            .setAction(DownloadForegroundService.ACTION_HOLD)
            .putExtra(DownloadForegroundService.EXTRA_TITLE, title)
            .putExtra(DownloadForegroundService.EXTRA_TEXT, text)
        ContextCompat.startForegroundService(context, intent)
    }

    // Encerrar por comando, e não por stopService: ele entra na fila depois do
    // `hold` pendente, que assim ainda chama startForeground (sem isso o app cai).
    private fun release(context: Context) {
        val intent = Intent(context, DownloadForegroundService::class.java)
            .setAction(DownloadForegroundService.ACTION_RELEASE)
        try {
            context.startService(intent)
        } finally {
            // Com o serviço já parado o comando é recusado em segundo plano,
            // mas o engine precisa ser solto mesmo assim.
            FlutterEngineKeeper.release(context)
        }
    }

    // Sem a permissão o serviço funciona, mas o aviso fica oculto.
    private fun askForNotifications(activity: Activity?) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU || askedForNotifications) return
        if (activity == null || activity.isFinishing || activity.isDestroyed) return
        val permission = Manifest.permission.POST_NOTIFICATIONS
        if (activity.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED) return
        askedForNotifications = true
        activity.requestPermissions(arrayOf(permission), PERMISSION_REQUEST_CODE)
    }
}
