import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { resolvePlayableMediaSrc } from "@/adapters/tauriDesktopLibraryAdapter";
import type { PreviewPlayerTrack } from "@/components/shell/DesktopPlayerDockPreview";
import type { LibraryMediaItem, PlaylistSummary } from "@/domain/mediaCategorization";
import {
  canStepBackwardInQueue,
  canStepForwardInQueue,
  computeSkippedPositionSeconds,
  createEmptyPlaybackQueueState,
  enqueueTrackNextOrEnd,
  getCurrentQueuedTrack,
  getOrderedQueueTracks,
  type PlaybackQueueState,
  type PodcastPlaybackRate,
  removeTrackFromPlaybackQueue,
  resolveInitialResumeSeconds,
  selectQueuedTrackById,
  startPlaybackQueue,
  stepPlaybackQueue,
  togglePlaybackShuffle,
  updateTrackInPlaybackQueue,
} from "@/domain/playbackQueueEngine";
import type { DesktopLibraryPort } from "@/services/desktopLibraryPort";
import { usePodcastPositionPersistence } from "./usePodcastPositionPersistence";

export interface UseDesktopPlaybackControllerOptions {
  items: readonly LibraryMediaItem[];
  libraryPort: DesktopLibraryPort;
  onItemPositionPersisted?: (updatedItem: LibraryMediaItem) => void;
  onPlaybackError?: (message: string) => void;
}

export function useDesktopPlaybackController({
  items,
  libraryPort,
  onItemPositionPersisted,
  onPlaybackError,
}: UseDesktopPlaybackControllerOptions) {
  const [queueState, setQueueState] = useState<PlaybackQueueState>(
    createEmptyPlaybackQueueState,
  );
  const [isPlaying, setIsPlaying] = useState(false);
  const [currentSeconds, setCurrentSeconds] = useState(0);
  const [podcastPlaybackRate, setPodcastPlaybackRate] =
    useState<PodcastPlaybackRate>(1);
  const [isQueueOpen, setIsQueueOpen] = useState(false);
  const currentSecondsRef = useRef(0);
  currentSecondsRef.current = currentSeconds;

  const handleTrackSaved = useCallback((saved: LibraryMediaItem) => {
    setQueueState((previous) => updateTrackInPlaybackQueue(previous, saved));
  }, []);

  const {
    playbackError,
    setPlaybackError,
    clearPlaybackError,
    markPersistedBaseline,
    shouldAutoPersistPosition,
    persistPosition,
  } = usePodcastPositionPersistence({
    libraryPort,
    onItemPositionPersisted,
    onTrackSaved: handleTrackSaved,
    onExternalError: onPlaybackError,
  });

  const currentTrack = useMemo(
    () => getCurrentQueuedTrack(queueState),
    [queueState],
  );
  const orderedQueueTracks = useMemo(
    () => getOrderedQueueTracks(queueState),
    [queueState],
  );

  useEffect(() => {
    setQueueState((previous) => {
      if (previous.tracks.length === 0) {
        return previous;
      }
      const byId = new Map(items.map((item) => [item.id, item]));
      let nextState = previous;
      for (const queued of previous.tracks) {
        const refreshed = byId.get(queued.id);
        if (!refreshed) {
          nextState = removeTrackFromPlaybackQueue(nextState, queued.id);
        } else if (refreshed !== queued) {
          nextState = updateTrackInPlaybackQueue(nextState, refreshed);
        }
      }
      return nextState;
    });
  }, [items]);

  const activateTrack = useCallback(
    (nextQueue: PlaybackQueueState, autoPlay = true) => {
      const nextTrack = getCurrentQueuedTrack(nextQueue);
      setQueueState(nextQueue);
      clearPlaybackError();
      if (!nextTrack) {
        setIsPlaying(false);
        setCurrentSeconds(0);
        return;
      }
      const resumeAt = resolveInitialResumeSeconds(nextTrack);
      markPersistedBaseline(nextTrack.id, resumeAt);
      setCurrentSeconds(resumeAt);
      setIsPlaying(autoPlay);
    },
    [clearPlaybackError, markPersistedBaseline],
  );

  const playableSrc = currentTrack
    ? resolvePlayableMediaSrc(currentTrack.filePath)
    : null;

  useEffect(() => {
    if (!isPlaying || !currentTrack || playableSrc) {
      return undefined;
    }
    const timer = window.setInterval(() => {
      const next = currentSecondsRef.current + 1;
      if (currentTrack.durationSeconds > 0 && next >= currentTrack.durationSeconds) {
        if (currentTrack.category === "podcast") {
          void persistPosition(currentTrack, 0);
        }
        if (canStepForwardInQueue(queueState)) {
          const stepped = stepPlaybackQueue(queueState, "next");
          const nextTrack = getCurrentQueuedTrack(stepped);
          setQueueState(stepped);
          setCurrentSeconds(nextTrack ? resolveInitialResumeSeconds(nextTrack) : 0);
          return;
        }
        setIsPlaying(false);
        setCurrentSeconds(currentTrack.durationSeconds);
        return;
      }
      setCurrentSeconds(next);
      if (
        currentTrack.category === "podcast" &&
        shouldAutoPersistPosition(currentTrack.id, next)
      ) {
        void persistPosition(currentTrack, next);
      }
    }, 1000);
    return () => window.clearInterval(timer);
  }, [
    currentTrack,
    isPlaying,
    persistPosition,
    playableSrc,
    queueState,
    shouldAutoPersistPosition,
  ]);

  const playMediaItem = useCallback(
    (item: LibraryMediaItem, sourceItems?: readonly LibraryMediaItem[]) => {
      if (currentTrack && currentTrack.id !== item.id) {
        void persistPosition(currentTrack, currentSeconds);
      }
      const tracksForQueue =
        sourceItems && sourceItems.length > 0 ? sourceItems : [item];
      const nextQueue = startPlaybackQueue({
        tracks: tracksForQueue,
        startTrackId: item.id,
        shuffleEnabled: queueState.shuffleEnabled,
      });
      activateTrack(nextQueue, true);
    },
    [activateTrack, currentSeconds, currentTrack, persistPosition, queueState.shuffleEnabled],
  );

  const enqueueMediaItem = useCallback(
    (item: LibraryMediaItem, placement: "next" | "end" = "end") => {
      const wasEmpty = queueState.tracks.length === 0;
      const nextQueue = enqueueTrackNextOrEnd(queueState, item, placement);
      setQueueState(nextQueue);
      if (wasEmpty) {
        setCurrentSeconds(resolveInitialResumeSeconds(item));
        setIsPlaying(false);
      }
    },
    [queueState],
  );

  const playPlaylist = useCallback(
    (
      playlist: PlaylistSummary,
      tracks: readonly LibraryMediaItem[],
      startTrackId?: string,
    ) => {
      if (tracks.length === 0) {
        return;
      }
      if (currentTrack) {
        void persistPosition(currentTrack, currentSeconds);
      }
      const nextQueue = startPlaybackQueue({
        tracks,
        startTrackId,
        shuffleEnabled: queueState.shuffleEnabled,
        activePlaylistId: playlist.id,
        activePlaylistName: playlist.name,
      });
      activateTrack(nextQueue, true);
    },
    [activateTrack, currentSeconds, currentTrack, persistPosition, queueState.shuffleEnabled],
  );

  const togglePlayPause = useCallback(() => {
    if (!currentTrack) {
      return;
    }
    if (isPlaying) {
      void persistPosition(currentTrack, currentSecondsRef.current);
      setIsPlaying(false);
      return;
    }
    clearPlaybackError();
    setIsPlaying(true);
  }, [clearPlaybackError, currentTrack, isPlaying, persistPosition]);

  const seekToSeconds = useCallback(
    (nextSeconds: number) => {
      if (!currentTrack) {
        return;
      }
      const clamped = computeSkippedPositionSeconds(
        nextSeconds,
        0,
        currentTrack.durationSeconds,
      );
      setCurrentSeconds(clamped);
      void persistPosition(currentTrack, clamped);
    },
    [currentTrack, persistPosition],
  );

  const skipPodcastSeconds = useCallback(
    (deltaSeconds: number) => {
      if (!currentTrack) {
        return;
      }
      const next = computeSkippedPositionSeconds(
        currentSeconds,
        deltaSeconds,
        currentTrack.durationSeconds,
      );
      setCurrentSeconds(next);
      void persistPosition(currentTrack, next);
    },
    [currentSeconds, currentTrack, persistPosition],
  );

  const stepQueue = useCallback(
    (direction: "previous" | "next") => {
      if (currentTrack) {
        void persistPosition(currentTrack, currentSeconds);
      }
      const stepped = stepPlaybackQueue(queueState, direction);
      if (stepped.activeOrderPosition === queueState.activeOrderPosition) {
        return;
      }
      activateTrack(stepped, true);
    },
    [activateTrack, currentSeconds, currentTrack, persistPosition, queueState],
  );

  const selectQueuedTrack = useCallback(
    (track: LibraryMediaItem) => {
      if (currentTrack && currentTrack.id !== track.id) {
        void persistPosition(currentTrack, currentSeconds);
      }
      const nextQueue = selectQueuedTrackById(queueState, track.id);
      activateTrack(nextQueue, true);
    },
    [activateTrack, currentSeconds, currentTrack, persistPosition, queueState],
  );

  const removeQueuedTrack = useCallback(
    (mediaId: string) => {
      if (currentTrack?.id === mediaId) {
        void persistPosition(currentTrack, currentSeconds);
      }
      const nextQueue = removeTrackFromPlaybackQueue(queueState, mediaId);
      const nextCurrent = getCurrentQueuedTrack(nextQueue);
      setQueueState(nextQueue);
      if (!nextCurrent) {
        setIsPlaying(false);
        setCurrentSeconds(0);
      } else if (nextCurrent.id !== currentTrack?.id) {
        setCurrentSeconds(resolveInitialResumeSeconds(nextCurrent));
      }
    },
    [currentSeconds, currentTrack, persistPosition, queueState],
  );

  const toggleShuffle = useCallback(() => {
    setQueueState((previous) =>
      togglePlaybackShuffle(previous, !previous.shuffleEnabled),
    );
  }, []);

  const handleAudioTimeUpdate = useCallback(
    (seconds: number) => {
      const normalized = Math.max(0, Math.floor(seconds));
      setCurrentSeconds(normalized);
      if (
        currentTrack?.category === "podcast" &&
        shouldAutoPersistPosition(currentTrack.id, normalized)
      ) {
        void persistPosition(currentTrack, normalized);
      }
    },
    [currentTrack, persistPosition, shouldAutoPersistPosition],
  );

  const handleAudioEnded = useCallback(() => {
    if (currentTrack?.category === "podcast") {
      void persistPosition(currentTrack, 0);
    }
    if (canStepForwardInQueue(queueState)) {
      const stepped = stepPlaybackQueue(queueState, "next");
      activateTrack(stepped, true);
      return;
    }
    setIsPlaying(false);
  }, [activateTrack, currentTrack, persistPosition, queueState]);

  const handleAudioError = useCallback(
    (message: string) => {
      setIsPlaying(false);
      setPlaybackError(message);
      onPlaybackError?.(message);
    },
    [onPlaybackError, setPlaybackError],
  );

  const playerDockTrack: PreviewPlayerTrack | undefined = currentTrack
    ? {
        mediaId: currentTrack.id,
        title: currentTrack.title,
        author: currentTrack.author,
        category: currentTrack.category,
        coverArtPath: currentTrack.coverArtPath,
        currentSeconds,
        durationSeconds: currentTrack.durationSeconds,
        isPlaying,
        playbackRate:
          currentTrack.category === "podcast" ? podcastPlaybackRate : 1,
        shuffleEnabled: queueState.shuffleEnabled,
        playableSrc,
        canPrevious: canStepBackwardInQueue(queueState),
        canNext: canStepForwardInQueue(queueState),
        queueCount: orderedQueueTracks.length,
        activePlaylistName: queueState.activePlaylistName,
      }
    : undefined;

  return {
    playerDockTrack,
    orderedQueueTracks,
    activeTrackId: currentTrack?.id ?? null,
    activePlaylistName: queueState.activePlaylistName,
    shuffleEnabled: queueState.shuffleEnabled,
    isQueueOpen,
    playbackError,
    clearPlaybackError,
    playMediaItem,
    enqueueMediaItem,
    playPlaylist,
    togglePlayPause,
    seekToSeconds,
    skipPodcastSeconds,
    changePodcastPlaybackRate: setPodcastPlaybackRate,
    stepQueue,
    selectQueuedTrack,
    removeQueuedTrack,
    toggleShuffle,
    toggleQueueDrawer: () => setIsQueueOpen((prev) => !prev),
    closeQueueDrawer: () => setIsQueueOpen(false),
    handleAudioTimeUpdate,
    handleAudioEnded,
    handleAudioError,
  };
}
