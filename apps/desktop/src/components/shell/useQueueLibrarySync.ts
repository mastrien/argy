import { type Dispatch, type SetStateAction, useEffect, useRef } from "react";
import type { LibraryMediaItem } from "@/domain/mediaCategorization";
import {
  getCurrentQueuedTrack,
  type PlaybackQueueState,
  removeTrackFromPlaybackQueue,
  updateTrackInPlaybackQueue,
} from "@/domain/playbackQueueEngine";

function syncQueueWithLibrary(
  state: PlaybackQueueState,
  items: readonly LibraryMediaItem[],
): PlaybackQueueState {
  const byId = new Map(items.map((item) => [item.id, item]));
  return state.tracks.reduce((next, queued) => {
    const refreshed = byId.get(queued.id);
    if (!refreshed) {
      return removeTrackFromPlaybackQueue(next, queued.id);
    }
    return refreshed === queued ? next : updateTrackInPlaybackQueue(next, refreshed);
  }, state);
}

export interface UseQueueLibrarySyncOptions {
  items: readonly LibraryMediaItem[];
  queueState: PlaybackQueueState;
  setQueueState: Dispatch<SetStateAction<PlaybackQueueState>>;
  /** A faixa atual saiu da biblioteca: outra (ou nenhuma) assumiu o lugar. */
  onCurrentReplaced: (next: LibraryMediaItem | undefined) => void;
}

export function useQueueLibrarySync({
  items,
  queueState,
  setQueueState,
  onCurrentReplaced,
}: UseQueueLibrarySyncOptions) {
  const latestRef = useRef({ queueState, onCurrentReplaced });
  latestRef.current = { queueState, onCurrentReplaced };

  useEffect(() => {
    const { queueState: before, onCurrentReplaced: replaced } = latestRef.current;
    setQueueState((previous) => syncQueueWithLibrary(previous, items));
    const after = getCurrentQueuedTrack(syncQueueWithLibrary(before, items));
    if (getCurrentQueuedTrack(before)?.id !== after?.id) {
      replaced(after);
    }
  }, [items, setQueueState]);
}
