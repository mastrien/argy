import type { MediaCategory, MediaSourceProvider } from "./mediaCategorization";
import {
  customPlaybackEndSeconds,
  effectivePlaybackStartSeconds,
  type PlaybackWindowSource,
} from "./playbackPadding";

export type PlaybackInteractionType =
  | "user_started"
  | "queued_play_next"
  | "queued_end"
  | "auto_advanced"
  | "skipped_next"
  | "skipped_previous"
  | "switched_track"
  | "removed_from_queue"
  | "completed";

/** Sinal para uma recomendação futura; sobrevive à exclusão da mídia. */
export interface PlaybackInteractionEvent {
  occurredAtEpochMs: number;
  localHour: number;
  /** 1 é segunda-feira e 7 é domingo, como no mobile. */
  localWeekday: number;
  eventType: PlaybackInteractionType;
  mediaId: string;
  title: string;
  author: string;
  sourceProvider: MediaSourceProvider;
  category: MediaCategory;
  durationSeconds: number;
  positionSeconds: number;
  listenedMs: number;
  completionRatio: number;
  shuffleEnabled: boolean;
  playlistId: string | null;
  playlistName: string | null;
  previousMediaId: string | null;
}

/** Fração ouvida da janela de reprodução, entre 0 e 1. */
export function computePlaybackCompletionRatio(
  track: PlaybackWindowSource,
  positionSeconds: number,
): number {
  const start = effectivePlaybackStartSeconds(track);
  const span = (customPlaybackEndSeconds(track) ?? track.durationSeconds) - start;
  if (span <= 0 || positionSeconds <= start) {
    return 0;
  }
  return Math.min(1, (positionSeconds - start) / span);
}
