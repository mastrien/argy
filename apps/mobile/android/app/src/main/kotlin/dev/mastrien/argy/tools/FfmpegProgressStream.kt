package dev.mastrien.argy.tools

import java.io.BufferedReader

private val DURATION = Regex("""Duration:\s*(\d+):(\d+):(\d+(?:\.\d+)?)""")
private val ELAPSED = Regex("""time=(\d+):(\d+):(\d+(?:\.\d+)?)""")

/** Converte `HH:MM:SS.xx` em segundos; `null` se o texto não casa. */
internal fun parseClockSeconds(text: String, pattern: Regex): Double? {
    val match = pattern.find(text) ?: return null
    val (hours, minutes, seconds) = match.destructured
    return hours.toDouble() * 3600 + minutes.toDouble() * 60 + seconds.toDouble()
}

/**
 * O ffmpeg escreve o progresso em stderr, separando as linhas por `\r`. Guarda
 * a duração total ("Duration:") e traduz cada "time=" em porcentagem; devolve
 * todo o texto lido em [collected] para a mensagem de erro.
 */
internal fun readProgressStream(
    reader: BufferedReader,
    collected: StringBuilder,
    onPercent: (Int) -> Unit,
) {
    var totalSeconds: Double? = null
    val line = StringBuilder()
    while (true) {
        val code = reader.read()
        if (code < 0) break
        val char = code.toChar()
        if (char != '\r' && char != '\n') {
            line.append(char)
            continue
        }
        val text = line.toString()
        line.setLength(0)
        collected.append(text).append('\n')
        totalSeconds = totalSeconds ?: parseClockSeconds(text, DURATION)
        val elapsed = parseClockSeconds(text, ELAPSED)
        if (elapsed != null && totalSeconds != null && totalSeconds > 0) {
            onPercent((elapsed * 100 / totalSeconds).toInt())
        }
    }
}
