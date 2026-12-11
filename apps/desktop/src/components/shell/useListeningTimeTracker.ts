import { useCallback, useEffect, useRef } from "react";
import type { ListeningRecord } from "@/domain/listeningStats";
import { ListeningTimeAccumulator } from "@/domain/listeningTimeAccumulator";
import type { LibraryMediaItem } from "@/domain/mediaCategorization";
import type { ListeningStatsPort } from "@/services/listeningStatsPort";

export interface UseListeningTimeTrackerOptions {
  statsPort: ListeningStatsPort;
  track: LibraryMediaItem | undefined;
  isPlaying: boolean;
  /** Cada mudança de posição é um sinal de que o áudio avançou. */
  currentSeconds: number;
}

export function useListeningTimeTracker({
  statsPort,
  track,
  isPlaying,
  currentSeconds,
}: UseListeningTimeTrackerOptions) {
  const accumulatorRef = useRef(new ListeningTimeAccumulator());
  const lastWriteRef = useRef(Promise.resolve());

  // Em série; uma falha perde só a fatia e nunca atinge a reprodução.
  const write = useCallback(
    (record: ListeningRecord | null) => {
      if (record) {
        lastWriteRef.current = lastWriteRef.current
          .then(() => statsPort.addListening(record))
          .catch((error: unknown) => {
            console.warn("Tempo ouvido não gravado:", error);
          });
      }
      return lastWriteRef.current;
    },
    [statsPort],
  );

  useEffect(() => {
    const playing = isPlaying && track ? track : null;
    void write(accumulatorRef.current.observe(playing, Date.now()));
  }, [track, isPlaying, currentSeconds, write]);

  /** Grava o acumulado, para a tela de estatísticas ler tudo. */
  const flushListening = useCallback(
    () => write(accumulatorRef.current.flush()),
    [write],
  );

  useEffect(() => {
    const flush = () => void flushListening();
    window.addEventListener("pagehide", flush);
    return () => {
      window.removeEventListener("pagehide", flush);
      flush();
    };
  }, [flushListening]);

  return flushListening;
}
