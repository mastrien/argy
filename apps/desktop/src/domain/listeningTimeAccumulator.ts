import { dayKeyOf, type ListeningRecord } from "./listeningStats";
import type { LibraryMediaItem } from "./mediaCategorization";

/** Eventos mais espaçados que isto não são tempo ouvido. */
export const LISTENING_MAX_GAP_MS = 5_000;
/** Quanto acumular antes de gravar; fechar o app perde no máximo isto. */
export const LISTENING_FLUSH_EVERY_MS = 15_000;

/**
 * Soma o tempo de relógio em que uma faixa tocou: um seek não conta e a
 * velocidade do podcast não infla o total.
 */
export class ListeningTimeAccumulator {
  private track: LibraryMediaItem | null = null;
  private lastTickMs = 0;
  private day = "";
  private pendingMs = 0;

  /** `playing` é a faixa tocando agora; devolve o que deve ser gravado. */
  observe(playing: LibraryMediaItem | null, nowMs: number): ListeningRecord | null {
    const today = dayKeyOf(new Date(nowMs));
    const elapsed = nowMs - this.lastTickMs;
    // O intervalo desde o último evento é de quem estava tocando antes.
    if (this.track && elapsed > 0 && elapsed <= LISTENING_MAX_GAP_MS) {
      this.pendingMs += elapsed;
    }
    const isBoundary = playing?.id !== this.track?.id || today !== this.day;
    const isFull = this.pendingMs >= LISTENING_FLUSH_EVERY_MS;
    const record = isBoundary || isFull ? this.flush() : null;
    this.track = playing;
    this.lastTickMs = nowMs;
    this.day = today;
    return record;
  }

  flush(): ListeningRecord | null {
    const { track, pendingMs, day } = this;
    if (!track || pendingMs <= 0) {
      return null;
    }
    this.pendingMs = 0;
    return {
      day,
      mediaId: track.id,
      title: track.title,
      author: track.author,
      sourceProvider: track.sourceProvider,
      category: track.category,
      listenedMs: Math.round(pendingMs),
    };
  }
}
