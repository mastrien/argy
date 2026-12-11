import { useEffect, useRef } from "react";
import type { LibraryMediaItem } from "@/domain/mediaCategorization";
import {
  customPlaybackEndSeconds,
  effectivePlaybackStartSeconds,
} from "@/domain/playbackPadding";

export interface UsePlaybackPaddingGuardOptions {
  track: LibraryMediaItem | undefined;
  currentSeconds: number;
  isPlaying: boolean;
  setCurrentSeconds: (seconds: number) => void;
  onReachEnd: () => void;
}

/**
 * Mantém a posição dentro do corte, inclusive quando ele é editado com a faixa
 * já carregada. Chegar ao fim definido tocando vale como o fim do arquivo.
 */
export function usePlaybackPaddingGuard({
  track,
  currentSeconds,
  isPlaying,
  setCurrentSeconds,
  onReachEnd,
}: UsePlaybackPaddingGuardOptions) {
  const onReachEndRef = useRef(onReachEnd);
  onReachEndRef.current = onReachEnd;
  const trackId = track?.id;
  const start = track ? effectivePlaybackStartSeconds(track) : 0;
  const end = track ? customPlaybackEndSeconds(track) : null;

  useEffect(() => {
    if (!trackId) {
      return;
    }
    if (currentSeconds < start) {
      setCurrentSeconds(start);
    } else if (end !== null && currentSeconds >= end) {
      if (isPlaying) {
        onReachEndRef.current();
      } else {
        setCurrentSeconds(end);
      }
    }
  }, [trackId, start, end, currentSeconds, isPlaying, setCurrentSeconds]);
}
