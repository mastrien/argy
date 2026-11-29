package dev.mastrien.argy.tools

import android.content.Context
import android.util.Log
import com.yausername.youtubedl_android.YoutubeDL
import java.util.concurrent.ExecutionException
import java.util.concurrent.Executors
import java.util.concurrent.Future
import java.util.concurrent.TimeUnit
import java.util.concurrent.TimeoutException

/**
 * O yt-dlp embutido no APK envelhece e o YouTube muda com frequência. No máximo
 * uma vez por dia, baixa a versão estável do repositório oficial; qualquer falha
 * mantém a versão que já está no aparelho.
 */
internal class YtDlpAutoUpdater(private val context: Context) {

    private val executor = Executors.newSingleThreadExecutor()
    private var pending: Future<*>? = null
    private var waitDeadlineMs = 0L

    /**
     * Bloqueia até a atualização terminar, por no máximo [MAX_WAIT_MS] contados
     * do início dela: a consulta de versão da biblioteca não tem timeout, e uma
     * atualização presa não pode segurar todos os downloads seguintes.
     */
    fun awaitUpdateIfStale() {
        val (update, deadline) = startIfStale() ?: return
        val remaining = deadline - System.currentTimeMillis()
        if (remaining <= 0) return
        try {
            update.get(remaining, TimeUnit.MILLISECONDS)
        } catch (error: TimeoutException) {
            Log.w(LOG_TAG, "Atualização do yt-dlp demorou; seguindo com a versão atual.")
        } catch (error: ExecutionException) {
            Log.w(LOG_TAG, "Falha ao atualizar o yt-dlp.", error.cause)
        }
    }

    @Synchronized
    private fun startIfStale(): Pair<Future<*>, Long>? {
        val running = pending
        if (running != null && !running.isDone) return running to waitDeadlineMs
        val preferences = context.getSharedPreferences(PREFERENCES_NAME, Context.MODE_PRIVATE)
        val sinceLastCheck = System.currentTimeMillis() - preferences.getLong(LAST_CHECK_KEY, 0L)
        if (sinceLastCheck in 0 until CHECK_INTERVAL_MS) return null
        val update = executor.submit {
            YoutubeDL.getInstance().updateYoutubeDL(context, YoutubeDL.UpdateChannel.STABLE)
            // Só um sucesso adia a próxima tentativa.
            preferences.edit().putLong(LAST_CHECK_KEY, System.currentTimeMillis()).apply()
        }
        pending = update
        waitDeadlineMs = System.currentTimeMillis() + MAX_WAIT_MS
        return update to waitDeadlineMs
    }

    private companion object {
        const val LOG_TAG = "ArgyYtDlpUpdate"
        const val PREFERENCES_NAME = "argy_yt_dlp_update"
        const val LAST_CHECK_KEY = "lastSuccessfulCheckEpochMs"
        val CHECK_INTERVAL_MS = TimeUnit.HOURS.toMillis(24)
        val MAX_WAIT_MS = TimeUnit.SECONDS.toMillis(60)
    }
}
