import { type Dispatch, type MutableRefObject, type SetStateAction, useEffect } from "react";
import type { LibraryMediaItem } from "@/domain/mediaCategorization";
import {
  canStepForwardInQueue,
  getCurrentQueuedTrack,
  type PlaybackQueueState,
  resolveInitialResumeSeconds,
  stepPlaybackQueue,
} from "@/domain/playbackQueueEngine";

export interface UseSimulatedPlaybackClockOptions {
  track: LibraryMediaItem | undefined;
  isPlaying: boolean;
  hasAudioFile: boolean;
  queueState: PlaybackQueueState;
  currentSecondsRef: MutableRefObject<number>;
  setQueueState: Dispatch<SetStateAction<PlaybackQueueState>>;
  setIsPlaying: (isPlaying: boolean) => void;
  setCurrentSeconds: (seconds: number) => void;
  persistPosition: (track: LibraryMediaItem, seconds: number) => Promise<void>;
  shouldAutoPersistPosition: (mediaId: string, seconds: number) => boolean;
}

/** Fora do Tauri não há arquivo tocável: um relógio faz o papel do áudio. */
export function useSimulatedPlaybackClock({
  track,
  isPlaying,
  hasAudioFile,
  queueState,
  currentSecondsRef,
  setQueueState,
  setIsPlaying,
  setCurrentSeconds,
  persistPosition,
  shouldAutoPersistPosition,
}: UseSimulatedPlaybackClockOptions) {
  useEffect(() => {
    if (!isPlaying || !track || hasAudioFile) {
      return undefined;
    }
    const timer = window.setInterval(() => {
      const next = currentSecondsRef.current + 1;
      if (track.durationSeconds > 0 && next >= track.durationSeconds) {
        if (track.category === "podcast") {
          void persistPosition(track, 0);
        }
        if (canStepForwardInQueue(queueState)) {
          const stepped = stepPlaybackQueue(queueState, "next");
          const nextTrack = getCurrentQueuedTrack(stepped);
          setQueueState(stepped);
          setCurrentSeconds(nextTrack ? resolveInitialResumeSeconds(nextTrack) : 0);
          return;
        }
        setIsPlaying(false);
        setCurrentSeconds(track.durationSeconds);
        return;
      }
      setCurrentSeconds(next);
      if (
        track.category === "podcast" &&
        shouldAutoPersistPosition(track.id, next)
      ) {
        void persistPosition(track, next);
      }
    }, 1000);
    return () => window.clearInterval(timer);
  }, [
    track,
    isPlaying,
    persistPosition,
    hasAudioFile,
    queueState,
    shouldAutoPersistPosition,
    currentSecondsRef,
    setQueueState,
    setIsPlaying,
    setCurrentSeconds,
  ]);
}
