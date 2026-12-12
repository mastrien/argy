import { type Dispatch, type SetStateAction, useCallback } from "react";
import type { LibraryMediaItem } from "@/domain/mediaCategorization";
import type {
  PlaybackInteractionRecorder,
  PlaybackMoment,
} from "@/domain/playbackInteractionRecorder";
import {
  getCurrentQueuedTrack,
  type PlaybackQueueState,
  removeTrackFromPlaybackQueue,
  resolveInitialResumeSeconds,
  selectQueuedTrackById,
  stepPlaybackQueue,
} from "@/domain/playbackQueueEngine";

export interface UseQueueActionsOptions {
  queueState: PlaybackQueueState;
  currentTrack: LibraryMediaItem | undefined;
  currentSeconds: number;
  setQueueState: Dispatch<SetStateAction<PlaybackQueueState>>;
  setIsPlaying: (isPlaying: boolean) => void;
  setCurrentSeconds: (seconds: number) => void;
  activateTrack: (nextQueue: PlaybackQueueState, autoPlay?: boolean) => void;
  persistPosition: (track: LibraryMediaItem, seconds: number) => Promise<void>;
  interactions: PlaybackInteractionRecorder;
  playbackMoment: () => PlaybackMoment;
}

/** Avançar, voltar, escolher e remover faixas da fila. */
export function useQueueActions({
  queueState,
  currentTrack,
  currentSeconds,
  setQueueState,
  setIsPlaying,
  setCurrentSeconds,
  activateTrack,
  persistPosition,
  interactions,
  playbackMoment,
}: UseQueueActionsOptions) {
  const stepQueue = useCallback(
    (direction: "previous" | "next") => {
      if (currentTrack) {
        void persistPosition(currentTrack, currentSeconds);
      }
      const stepped = stepPlaybackQueue(queueState, direction);
      if (stepped.activeOrderPosition === queueState.activeOrderPosition) {
        return;
      }
      interactions.stepped(direction, playbackMoment(), stepped);
      activateTrack(stepped, true);
    },
    [
      activateTrack,
      currentSeconds,
      currentTrack,
      interactions,
      persistPosition,
      playbackMoment,
      queueState,
    ],
  );

  const selectQueuedTrack = useCallback(
    (track: LibraryMediaItem) => {
      if (currentTrack && currentTrack.id !== track.id) {
        void persistPosition(currentTrack, currentSeconds);
      }
      const nextQueue = selectQueuedTrackById(queueState, track.id);
      interactions.selected(playbackMoment(), nextQueue);
      activateTrack(nextQueue, true);
    },
    [
      activateTrack,
      currentSeconds,
      currentTrack,
      interactions,
      persistPosition,
      playbackMoment,
      queueState,
    ],
  );

  const removeQueuedTrack = useCallback(
    (mediaId: string) => {
      if (currentTrack?.id === mediaId) {
        void persistPosition(currentTrack, currentSeconds);
      }
      const nextQueue = removeTrackFromPlaybackQueue(queueState, mediaId);
      const nextCurrent = getCurrentQueuedTrack(nextQueue);
      const removed = queueState.tracks.find((track) => track.id === mediaId);
      if (removed) {
        interactions.removed(removed, playbackMoment(), nextQueue);
      }
      setQueueState(nextQueue);
      if (!nextCurrent) {
        setIsPlaying(false);
        setCurrentSeconds(0);
      } else if (nextCurrent.id !== currentTrack?.id) {
        setCurrentSeconds(resolveInitialResumeSeconds(nextCurrent));
      }
    },
    [
      currentSeconds,
      currentTrack,
      interactions,
      persistPosition,
      playbackMoment,
      queueState,
      setCurrentSeconds,
      setIsPlaying,
      setQueueState,
    ],
  );

  return { stepQueue, selectQueuedTrack, removeQueuedTrack };
}
