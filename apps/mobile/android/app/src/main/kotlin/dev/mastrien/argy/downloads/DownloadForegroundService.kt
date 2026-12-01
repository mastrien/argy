package dev.mastrien.argy.downloads

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.ComponentName
import android.content.Intent
import android.content.ServiceConnection
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.util.Log
import androidx.core.app.NotificationCompat
import com.ryanheise.audioservice.AudioService

/**
 * Mantém o processo, e com ele a fila de downloads em Dart, vivo fora da tela.
 *
 * Além do foreground service, é preciso ficar ligado ao `AudioService`: sem
 * música tocando, o audio_service o destrói quando a activity sai e, junto,
 * chama `disposeFlutterEngine()`, que levaria a fila embora.
 */
class DownloadForegroundService : Service() {
    private var wakeLock: PowerManager.WakeLock? = null
    private var holdsFlutterEngine = false
    private val engineHolder = object : ServiceConnection {
        override fun onServiceConnected(name: ComponentName?, binder: IBinder?) = Unit
        override fun onServiceDisconnected(name: ComponentName?) = Unit
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action != ACTION_HOLD) {
            stopHolding()
            stopSelfResult(startId)
            return START_NOT_STICKY
        }
        try {
            showForegroundNotice(intent)
            keepCpuAwake()
            keepFlutterEngine()
        } catch (error: RuntimeException) {
            // No Android 15, a cota diária de dataSync esgotada recusa o início.
            Log.w(LOG_TAG, "Segundo plano indisponível", error)
            stopHolding()
            stopSelf()
        }
        // Se o processo morrer, a fila morre junto: não há o que retomar sozinho.
        return START_NOT_STICKY
    }

    // Android 15: ao esgotar a cota de dataSync, não parar derruba o app.
    override fun onTimeout(startId: Int, fgsType: Int) {
        Log.w(LOG_TAG, "Tempo máximo em segundo plano atingido")
        stopHolding()
        stopSelf()
    }

    override fun onDestroy() {
        stopHolding()
        super.onDestroy()
    }

    private fun showForegroundNotice(intent: Intent) {
        val notice = buildNotice(
            intent.getStringExtra(EXTRA_TITLE),
            intent.getStringExtra(EXTRA_TEXT),
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(NOTICE_ID, notice, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        } else {
            startForeground(NOTICE_ID, notice)
        }
    }

    private fun buildNotice(title: String?, text: String?): Notification {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                NOTICE_CHANNEL_ID,
                "Downloads do Argy",
                NotificationManager.IMPORTANCE_LOW,
            )
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        }
        val openApp = packageManager.getLaunchIntentForPackage(packageName)?.let {
            PendingIntent.getActivity(this, 0, it, PendingIntent.FLAG_IMMUTABLE)
        }
        return NotificationCompat.Builder(this, NOTICE_CHANNEL_ID)
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle(title)
            .setContentText(text)
            .setContentIntent(openApp)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .build()
    }

    // O foreground service não impede a CPU de dormir com a tela apagada.
    private fun keepCpuAwake() {
        if (wakeLock?.isHeld == true) return
        wakeLock = getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "argy:downloads")
            .apply {
                setReferenceCounted(false)
                acquire(MAX_WAKE_LOCK_MS)
            }
    }

    private fun keepFlutterEngine() {
        if (holdsFlutterEngine) return
        val audioService = Intent(this, AudioService::class.java)
            .setAction("android.media.browse.MediaBrowserService")
        holdsFlutterEngine = bindService(audioService, engineHolder, BIND_AUTO_CREATE)
    }

    private fun stopHolding() {
        wakeLock?.takeIf { it.isHeld }?.release()
        wakeLock = null
        if (holdsFlutterEngine) {
            holdsFlutterEngine = false
            unbindService(engineHolder)
        }
        stopForeground(STOP_FOREGROUND_REMOVE)
    }

    companion object {
        const val ACTION_HOLD = "dev.mastrien.argy.downloads.HOLD"
        const val ACTION_RELEASE = "dev.mastrien.argy.downloads.RELEASE"
        const val EXTRA_TITLE = "title"
        const val EXTRA_TEXT = "text"
        private const val NOTICE_CHANNEL_ID = "dev.mastrien.argy.downloads"
        private const val NOTICE_ID = 4102
        private const val LOG_TAG = "ArgyDownloads"

        // Mesmo teto diário que o Android 15 dá ao tipo dataSync.
        private const val MAX_WAKE_LOCK_MS = 6L * 60 * 60 * 1000
    }
}
