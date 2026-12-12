import type { LibraryMediaItem } from "@/domain/mediaCategorization";
import { effectivePlaybackStartSeconds } from "@/domain/playbackPadding";
import {
  canStepBackwardInQueue,
  canStepForwardInQueue,
  type PlaybackQueueState,
  type PodcastPlaybackRate,
} from "@/domain/playbackQueueEngine";
import type { PreviewPlayerTrack } from "./DesktopPlayerDockPreview";

export interface BuildPlayerDockTrackInput {
  track: LibraryMediaItem;
  queueState: PlaybackQueueState;
  currentSeconds: number;
  isPlaying: boolean;
  podcastPlaybackRate: PodcastPlaybackRate;
  playableSrc: string | null;
}

export function buildPlayerDockTrack({
  track,
  queueState,
  currentSeconds,
  isPlaying,
  podcastPlaybackRate,
  playableSrc,
}: BuildPlayerDockTrackInput): PreviewPlayerTrack {
  return {
    mediaId: track.id,
    title: track.title,
    author: track.author,
    category: track.category,
    coverArtPath: track.coverArtPath,
    currentSeconds,
    durationSeconds: track.durationSeconds,
    startSeconds: effectivePlaybackStartSeconds(track),
    isPlaying,
    playbackRate: track.category === "podcast" ? podcastPlaybackRate : 1,
    shuffleEnabled: queueState.shuffleEnabled,
    playableSrc,
    canPrevious: canStepBackwardInQueue(queueState),
    canNext: canStepForwardInQueue(queueState),
    queueCount: queueState.orderIndices.length,
    activePlaylistName: queueState.activePlaylistName,
  };
}
