import { type MutableRefObject, useEffect, useRef } from "react";
import type { LibraryMediaItem } from "@/domain/mediaCategorization";

export interface UseSimulatedPlaybackClockOptions {
  track: LibraryMediaItem | undefined;
  isPlaying: boolean;
  hasAudioFile: boolean;
  currentSecondsRef: MutableRefObject<number>;
  setCurrentSeconds: (seconds: number) => void;
  onReachEnd: () => void;
  persistPosition: (track: LibraryMediaItem, seconds: number) => Promise<void>;
  shouldAutoPersistPosition: (mediaId: string, seconds: number) => boolean;
}

/** Fora do Tauri não há arquivo tocável: um relógio faz o papel do áudio. */
export function useSimulatedPlaybackClock(options: UseSimulatedPlaybackClockOptions) {
  const { track, isPlaying, hasAudioFile } = options;
  const latestRef = useRef(options);
  latestRef.current = options;

  useEffect(() => {
    if (!isPlaying || !track || hasAudioFile) {
      return undefined;
    }
    const timer = window.setInterval(() => {
      const current = latestRef.current;
      const next = current.currentSecondsRef.current + 1;
      if (track.durationSeconds > 0 && next >= track.durationSeconds) {
        current.setCurrentSeconds(track.durationSeconds);
        current.onReachEnd();
        return;
      }
      current.setCurrentSeconds(next);
      if (track.category === "podcast" && current.shouldAutoPersistPosition(track.id, next)) {
        void current.persistPosition(track, next);
      }
    }, 1000);
    return () => window.clearInterval(timer);
  }, [track, isPlaying, hasAudioFile]);
}
