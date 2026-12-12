import { hasLocalAudio } from "./localAudio";
import {
  customPlaybackEndSeconds,
  effectivePlaybackStartSeconds,
} from "./playbackPadding";
import type { LibraryMediaItem } from "@/domain/mediaCategorization";

export const PODCAST_PLAYBACK_RATES = [1, 1.25, 1.5, 1.75, 2] as const;
export type PodcastPlaybackRate = (typeof PODCAST_PLAYBACK_RATES)[number];

export interface PlaybackQueueState {
  tracks: readonly LibraryMediaItem[];
  orderIndices: readonly number[];
  activeOrderPosition: number;
  shuffleEnabled: boolean;
  activePlaylistId: string | null;
  activePlaylistName: string | null;
}

export interface StartPlaybackQueueOptions {
  tracks: readonly LibraryMediaItem[];
  startTrackId?: string;
  shuffleEnabled?: boolean;
  activePlaylistId?: string | null;
  activePlaylistName?: string | null;
  randomSource?: () => number;
}

export function createEmptyPlaybackQueueState(): PlaybackQueueState {
  return {
    tracks: [],
    orderIndices: [],
    activeOrderPosition: -1,
    shuffleEnabled: false,
    activePlaylistId: null,
    activePlaylistName: null,
  };
}

export function resolveInitialResumeSeconds(item: LibraryMediaItem): number {
  const start = effectivePlaybackStartSeconds(item);
  if (item.category !== "podcast") {
    return start;
  }
  const saved = Number.isFinite(item.lastPositionSeconds)
    ? Math.max(0, Math.floor(item.lastPositionSeconds))
    : 0;
  const end = customPlaybackEndSeconds(item) ?? item.durationSeconds;
  if (end > 0 && saved >= end) {
    return start;
  }
  return Math.max(start, saved);
}

export function computeSkippedPositionSeconds(
  currentSeconds: number,
  deltaSeconds: number,
  durationSeconds: number,
): number {
  const base = Number.isFinite(currentSeconds) ? currentSeconds : 0;
  const candidate = Math.max(0, Math.floor(base + deltaSeconds));
  if (!Number.isFinite(durationSeconds) || durationSeconds <= 0) {
    return candidate;
  }
  return Math.min(Math.floor(durationSeconds), candidate);
}

export function isSupportedPodcastPlaybackRate(
  value: number,
): value is PodcastPlaybackRate {
  return (PODCAST_PLAYBACK_RATES as readonly number[]).includes(value);
}

export function getCurrentQueuedTrack(
  state: PlaybackQueueState,
): LibraryMediaItem | undefined {
  if (
    state.activeOrderPosition < 0 ||
    state.activeOrderPosition >= state.orderIndices.length
  ) {
    return undefined;
  }
  const trackIndex = state.orderIndices[state.activeOrderPosition];
  return trackIndex === undefined ? undefined : state.tracks[trackIndex];
}

export function getOrderedQueueTracks(
  state: PlaybackQueueState,
): readonly LibraryMediaItem[] {
  return state.orderIndices
    .map((index) => state.tracks[index])
    .filter((track): track is LibraryMediaItem => track !== undefined);
}

export function canStepBackwardInQueue(state: PlaybackQueueState): boolean {
  return state.activeOrderPosition > 0;
}

export function canStepForwardInQueue(state: PlaybackQueueState): boolean {
  return (
    state.activeOrderPosition >= 0 &&
    state.activeOrderPosition < state.orderIndices.length - 1
  );
}

function shuffleIndices(
  indices: number[],
  randomSource: () => number,
): number[] {
  const copy = [...indices];
  for (let i = copy.length - 1; i > 0; i -= 1) {
    const raw = randomSource();
    const normalized = Number.isFinite(raw) ? Math.min(0.999999, Math.max(0, raw)) : 0;
    const swapIndex = Math.floor(normalized * (i + 1));
    const currentVal = copy[i];
    const swapVal = copy[swapIndex];
    if (currentVal !== undefined && swapVal !== undefined) {
      copy[i] = swapVal;
      copy[swapIndex] = currentVal;
    }
  }
  return copy;
}

function buildShuffledOrderWithPinnedFirst(
  totalCount: number,
  pinnedIndex: number,
  randomSource: () => number,
): number[] {
  const remaining = Array.from({ length: totalCount }, (_, index) => index).filter(
    (index) => index !== pinnedIndex,
  );
  return [pinnedIndex, ...shuffleIndices(remaining, randomSource)];
}

function deduplicateTracks(
  tracks: readonly LibraryMediaItem[],
): LibraryMediaItem[] {
  const seenIds = new Set<string>();
  const unique: LibraryMediaItem[] = [];
  for (const track of tracks) {
    if (!seenIds.has(track.id)) {
      seenIds.add(track.id);
      unique.push(track);
    }
  }
  return unique;
}

export function startPlaybackQueue({
  tracks,
  startTrackId,
  shuffleEnabled = false,
  activePlaylistId = null,
  activePlaylistName = null,
  randomSource = Math.random,
}: StartPlaybackQueueOptions): PlaybackQueueState {
  const uniqueTracks = deduplicateTracks(tracks.filter(hasLocalAudio));
  if (uniqueTracks.length === 0) {
    return {
      ...createEmptyPlaybackQueueState(),
      shuffleEnabled,
      activePlaylistId,
      activePlaylistName,
    };
  }

  const foundIndex = startTrackId
    ? uniqueTracks.findIndex((track) => track.id === startTrackId)
    : -1;
  const startIndex = foundIndex >= 0 ? foundIndex : 0;

  if (shuffleEnabled) {
    return {
      tracks: uniqueTracks,
      orderIndices: buildShuffledOrderWithPinnedFirst(
        uniqueTracks.length,
        startIndex,
        randomSource,
      ),
      activeOrderPosition: 0,
      shuffleEnabled: true,
      activePlaylistId,
      activePlaylistName,
    };
  }

  return {
    tracks: uniqueTracks,
    orderIndices: uniqueTracks.map((_, index) => index),
    activeOrderPosition: startIndex,
    shuffleEnabled: false,
    activePlaylistId,
    activePlaylistName,
  };
}

export function enqueueTrackNextOrEnd(
  state: PlaybackQueueState,
  track: LibraryMediaItem,
  placement: "next" | "end",
): PlaybackQueueState {
  if (!hasLocalAudio(track)) {
    return state;
  }
  if (state.tracks.length === 0) {
    return startPlaybackQueue({
      tracks: [track],
      startTrackId: track.id,
      shuffleEnabled: state.shuffleEnabled,
    });
  }

  const existingIndex = state.tracks.findIndex((item) => item.id === track.id);
  if (existingIndex >= 0) {
    if (placement === "end") {
      return state;
    }
    const currentOrderSlot = state.orderIndices.indexOf(existingIndex);
    if (currentOrderSlot === state.activeOrderPosition || currentOrderSlot < 0) {
      return state;
    }
    const activeTrackIndex = state.orderIndices[state.activeOrderPosition];
    const remainingOrder = state.orderIndices.filter(
      (index) => index !== existingIndex,
    );
    const updatedActivePos =
      activeTrackIndex === undefined
        ? 0
        : remainingOrder.indexOf(activeTrackIndex);
    const insertAt = Math.max(0, updatedActivePos + 1);
    remainingOrder.splice(insertAt, 0, existingIndex);
    return {
      ...state,
      orderIndices: remainingOrder,
      activeOrderPosition: updatedActivePos,
    };
  }

  const nextTracks = [...state.tracks, track];
  const newIndex = nextTracks.length - 1;
  const nextOrder = [...state.orderIndices];
  if (placement === "next" && state.activeOrderPosition >= 0) {
    nextOrder.splice(state.activeOrderPosition + 1, 0, newIndex);
  } else {
    nextOrder.push(newIndex);
  }

  return {
    ...state,
    tracks: nextTracks,
    orderIndices: nextOrder,
  };
}

export function removeTrackFromPlaybackQueue(
  state: PlaybackQueueState,
  trackId: string,
): PlaybackQueueState {
  const removedIndex = state.tracks.findIndex((track) => track.id === trackId);
  if (removedIndex < 0) {
    return state;
  }

  const nextTracks = state.tracks.filter((track) => track.id !== trackId);
  if (nextTracks.length === 0) {
    return {
      ...createEmptyPlaybackQueueState(),
      shuffleEnabled: state.shuffleEnabled,
    };
  }

  const activeTrackId = getCurrentQueuedTrack(state)?.id;
  const remappedOrder = state.orderIndices
    .filter((index) => index !== removedIndex)
    .map((index) => (index > removedIndex ? index - 1 : index));

  let nextActivePosition = 0;
  if (activeTrackId && activeTrackId !== trackId) {
    const survivingTrackIndex = nextTracks.findIndex(
      (track) => track.id === activeTrackId,
    );
    const foundSlot = remappedOrder.indexOf(survivingTrackIndex);
    nextActivePosition = foundSlot >= 0 ? foundSlot : 0;
  } else {
    nextActivePosition = Math.min(
      Math.max(0, state.activeOrderPosition),
      remappedOrder.length - 1,
    );
  }

  return {
    ...state,
    tracks: nextTracks,
    orderIndices: remappedOrder,
    activeOrderPosition: nextActivePosition,
  };
}

export function selectQueuedTrackById(
  state: PlaybackQueueState,
  trackId: string,
): PlaybackQueueState {
  const targetTrackIndex = state.tracks.findIndex((track) => track.id === trackId);
  if (targetTrackIndex < 0) {
    return state;
  }
  const slot = state.orderIndices.indexOf(targetTrackIndex);
  if (slot < 0) {
    return state;
  }
  return {
    ...state,
    activeOrderPosition: slot,
  };
}

export function togglePlaybackShuffle(
  state: PlaybackQueueState,
  enabled: boolean,
  randomSource: () => number = Math.random,
): PlaybackQueueState {
  if (state.tracks.length === 0) {
    return { ...state, shuffleEnabled: enabled };
  }
  const rawCurrentIndex =
    state.activeOrderPosition >= 0
      ? state.orderIndices[state.activeOrderPosition]
      : 0;
  const currentIndex = rawCurrentIndex ?? 0;

  if (enabled) {
    return {
      ...state,
      orderIndices: buildShuffledOrderWithPinnedFirst(
        state.tracks.length,
        currentIndex,
        randomSource,
      ),
      activeOrderPosition: 0,
      shuffleEnabled: true,
    };
  }

  return {
    ...state,
    orderIndices: state.tracks.map((_, index) => index),
    activeOrderPosition: currentIndex,
    shuffleEnabled: false,
  };
}

export function stepPlaybackQueue(
  state: PlaybackQueueState,
  direction: "previous" | "next",
): PlaybackQueueState {
  if (state.orderIndices.length === 0 || state.activeOrderPosition < 0) {
    return state;
  }
  if (direction === "previous") {
    return {
      ...state,
      activeOrderPosition: Math.max(0, state.activeOrderPosition - 1),
    };
  }
  const nextPosition = Math.min(
    state.orderIndices.length - 1,
    state.activeOrderPosition + 1,
  );
  return {
    ...state,
    activeOrderPosition: nextPosition,
  };
}

export function updateTrackInPlaybackQueue(
  state: PlaybackQueueState,
  updatedItem: LibraryMediaItem,
): PlaybackQueueState {
  const index = state.tracks.findIndex((track) => track.id === updatedItem.id);
  if (index < 0) {
    return state;
  }
  const nextTracks = [...state.tracks];
  nextTracks[index] = updatedItem;
  return {
    ...state,
    tracks: nextTracks,
  };
}
