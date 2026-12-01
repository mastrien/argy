package dev.mastrien.argy.downloads

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.os.IBinder
import android.util.Log
import com.ryanheise.audioservice.AudioService

/**
 * Sem música tocando, o audio_service destrói o `AudioService` quando a activity
 * sai e, junto, chama `disposeFlutterEngine()`, que levaria a fila de downloads
 * embora. Uma ligação ao serviço evita isso.
 *
 * A ligação é do contexto da aplicação, e não do [DownloadForegroundService]:
 * se o Android parar ou recusar o foreground service, a fila precisa continuar.
 * Só o `release` do Dart, com a fila vazia, a desfaz.
 */
object FlutterEngineKeeper {
    private const val LOG_TAG = "ArgyDownloads"
    private var isBound = false
    private val connection = object : ServiceConnection {
        override fun onServiceConnected(name: ComponentName?, binder: IBinder?) = Unit
        override fun onServiceDisconnected(name: ComponentName?) = Unit
    }

    fun keep(context: Context) {
        if (isBound) return
        val app = context.applicationContext
        val audioService = Intent(app, AudioService::class.java)
            .setAction("android.media.browse.MediaBrowserService")
        isBound = app.bindService(audioService, connection, Context.BIND_AUTO_CREATE)
        if (!isBound) {
            // O Android pede o unbind mesmo quando o bind é recusado.
            app.unbindService(connection)
            Log.w(LOG_TAG, "Não foi possível segurar o engine do Flutter")
        }
    }

    fun release(context: Context) {
        if (!isBound) return
        isBound = false
        context.applicationContext.unbindService(connection)
    }
}
