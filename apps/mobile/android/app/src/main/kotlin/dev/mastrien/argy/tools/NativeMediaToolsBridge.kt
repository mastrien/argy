package dev.mastrien.argy.tools

import android.content.Context
import android.os.Handler
import android.os.Looper
import com.yausername.ffmpeg.FFmpeg
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLRequest
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.CancellationException
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors

/**
 * Ponte entre o Dart (`MethodChannelMediaTools`) e as ferramentas nativas:
 * yt-dlp pelo youtubedl-android e ffmpeg/ffprobe como executáveis do pacote
 * `ffmpeg` do mesmo projeto (`libffmpeg.so` e `libffprobe.so` ficam no
 * diretório de bibliotecas nativas, o que exige extractNativeLibs).
 */
class NativeMediaToolsBridge private constructor(
    private val context: Context,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private val executor = Executors.newCachedThreadPool()
    private val mainHandler = Handler(Looper.getMainLooper())
    private val runningProcesses = ConcurrentHashMap<Int, Process>()
    private val cancelledOperations = ConcurrentHashMap.newKeySet<Int>()
    private val initLock = Any()
    private var initialized = false
    private var progressSink: EventChannel.EventSink? = null

    private fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, METHOD_CHANNEL).setMethodCallHandler(this)
        EventChannel(messenger, PROGRESS_CHANNEL).setStreamHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val operationId = call.argument<Int>("operationId")
        if (call.method == "cancelOperation" && operationId != null) {
            cancelOperation(operationId)
            result.success(null)
            return
        }
        if (call.method == "ytDlpPath") {
            executor.execute { resolveYtDlpPath(result) }
            return
        }
        val arguments = call.argument<List<String>>("arguments")
        if (operationId == null || arguments == null) {
            result.error("invalid_arguments", "operationId e arguments são obrigatórios.", null)
            return
        }
        executor.execute { runOperation(call.method, operationId, arguments, result) }
    }

    // Quem troca o arquivo é o Dart; aqui só se garante que ele já foi extraído.
    private fun resolveYtDlpPath(result: MethodChannel.Result) {
        try {
            ensureInitialized()
            val binary = File(context.noBackupFilesDir, "youtubedl-android/yt-dlp/yt-dlp")
            if (!binary.isFile) throw IllegalStateException("yt-dlp ausente em ${binary.path}")
            postSuccess(result, binary.absolutePath)
        } catch (error: Exception) {
            postError(result, "tool_failed", error.message ?: error.javaClass.simpleName)
        }
    }

    private fun runOperation(
        method: String,
        operationId: Int,
        arguments: List<String>,
        result: MethodChannel.Result,
    ) {
        try {
            ensureInitialized()
            // Um cancelamento que chegou durante a inicialização do yt-dlp (que
            // descompacta python e ffmpeg na primeira vez) ainda não achou processo.
            if (cancelledOperations.contains(operationId)) {
                throw CancellationException("Operação cancelada antes de iniciar.")
            }
            val output = when (method) {
                "runYtDlp" -> runYtDlp(operationId, arguments)
                "runFfmpeg" -> runNativeExecutable(operationId, FFMPEG_BINARY, arguments, reportsProgress = true)
                "runFfprobe" -> runNativeExecutable(operationId, FFPROBE_BINARY, arguments, reportsProgress = false)
                else -> {
                    postError(result, "not_implemented", "Método desconhecido: $method")
                    return
                }
            }
            postSuccess(result, output)
        } catch (error: Exception) {
            val wasCancelled = cancelledOperations.contains(operationId)
            val code = if (wasCancelled) "cancelled" else "tool_failed"
            postError(result, code, error.message ?: error.javaClass.simpleName)
        } finally {
            cancelledOperations.remove(operationId)
            runningProcesses.remove(operationId)
        }
    }

    private fun runYtDlp(operationId: Int, arguments: List<String>): String {
        val request = YoutubeDLRequest(emptyList<String>()).addCommands(arguments)
        val response = YoutubeDL.getInstance().execute(request, processIdFor(operationId)) { progress, _, _ ->
            emitProgress(operationId, progress.toInt())
        }
        return response.out
    }

    private fun runNativeExecutable(
        operationId: Int,
        binaryName: String,
        arguments: List<String>,
        reportsProgress: Boolean,
    ): String {
        val binary = File(context.applicationInfo.nativeLibraryDir, binaryName)
        val process = ProcessBuilder(listOf(binary.absolutePath) + arguments)
            .also { builder ->
                builder.environment()["LD_LIBRARY_PATH"] = ffmpegLibraryPath()
                builder.environment()["TMPDIR"] = context.cacheDir.absolutePath
            }
            .start()
        runningProcesses[operationId] = process
        val errors = StringBuilder()
        val errorReader = Thread {
            readProgressStream(process.errorStream.bufferedReader(), errors) { percent ->
                if (reportsProgress) emitProgress(operationId, percent)
            }
        }.also { it.start() }
        val output = process.inputStream.bufferedReader().readText()
        val exitCode = process.waitFor()
        errorReader.join()
        if (exitCode != 0) {
            throw IllegalStateException(errors.toString().lines().lastOrNull { it.isNotBlank() } ?: "$binaryName saiu com código $exitCode")
        }
        return output
    }

    private fun cancelOperation(operationId: Int) {
        cancelledOperations.add(operationId)
        YoutubeDL.getInstance().destroyProcessById(processIdFor(operationId))
        runningProcesses[operationId]?.destroy()
    }

    private fun ensureInitialized() {
        synchronized(initLock) {
            if (initialized) return
            YoutubeDL.getInstance().init(context.applicationContext)
            FFmpeg.getInstance().init(context.applicationContext)
            initialized = true
        }
    }

    private fun ffmpegLibraryPath(): String =
        FFMPEG_LIBRARY_PACKAGES.joinToString(":") { name ->
            File(context.noBackupFilesDir, "youtubedl-android/packages/$name/usr/lib").absolutePath
        }

    private fun emitProgress(operationId: Int, percent: Int) {
        val clamped = percent.coerceIn(0, 100)
        mainHandler.post { progressSink?.success(mapOf("id" to operationId, "percent" to clamped)) }
    }

    private fun postSuccess(result: MethodChannel.Result, value: String) =
        mainHandler.post { result.success(value) }

    private fun postError(result: MethodChannel.Result, code: String, message: String) =
        mainHandler.post { result.error(code, message, null) }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        progressSink = events
    }

    override fun onCancel(arguments: Any?) {
        progressSink = null
    }

    private fun processIdFor(operationId: Int) = "argy-$operationId"

    companion object {
        @Volatile
        private var instance: NativeMediaToolsBridge? = null

        /**
         * Uma só ponte por processo: o `audio_service` guarda o FlutterEngine e a
         * activity pode ser recriada com ele vivo, então registrar de novo precisa
         * manter os processos em andamento (cancelOperation) e o canal de progresso.
         */
        fun attach(context: Context, messenger: BinaryMessenger) {
            val bridge = instance ?: synchronized(this) {
                instance ?: NativeMediaToolsBridge(context.applicationContext).also { instance = it }
            }
            bridge.register(messenger)
        }

        const val METHOD_CHANNEL = "dev.argy.mobile/media_tools"
        const val PROGRESS_CHANNEL = "dev.argy.mobile/media_tools/progress"
        private const val FFMPEG_BINARY = "libffmpeg.so"
        private const val FFPROBE_BINARY = "libffprobe.so"

        // Parte das dependências do ffmpeg (libc++_shared, libcrypto, libexpat) só
        // vem no pacote python; a youtubedl-android usa esta mesma ordem.
        private val FFMPEG_LIBRARY_PACKAGES = listOf("python", "ffmpeg")
    }
}
