import { formatDurationTimestamp } from "./formatDurationTimestamp";

export interface PlaybackWindowSource {
  durationSeconds: number;
  playbackStartSeconds?: number;
  playbackEndSeconds?: number | null;
}

export interface PlaybackPadding {
  playbackStartSeconds: number;
  playbackEndSeconds: number | null;
}

const TIMESTAMP_HELP = "Use segundos (ex.: 10) ou mm:ss (ex.: 3:22).";
const TIMESTAMP_PATTERNS = [/^\d+$/, /^\d+:[0-5]\d$/, /^\d+:[0-5]\d:[0-5]\d$/];

/** `null` para campo vazio; lança quando o texto não é um instante. */
export function parsePlaybackTimestampSeconds(raw: string): number | null {
  const text = raw.trim();
  if (!text) {
    return null;
  }
  if (!TIMESTAMP_PATTERNS.some((pattern) => pattern.test(text))) {
    throw new Error(TIMESTAMP_HELP);
  }
  return text.split(":").reduce((total, part) => total * 60 + Number(part), 0);
}

export function formatPlaybackPaddingField(seconds: number | null | undefined): string {
  return seconds ? formatDurationTimestamp(seconds) : "";
}

export function validatePlaybackPadding(
  startSeconds: number,
  endSeconds: number | null,
  durationSeconds: number,
): PlaybackPadding {
  const limit = formatDurationTimestamp(durationSeconds);
  if (durationSeconds > 0 && startSeconds >= durationSeconds) {
    throw new Error(`O início deve ser menor que a duração (${limit}).`);
  }
  if (endSeconds !== null && endSeconds <= startSeconds) {
    throw new Error("O fim deve ser maior que o início.");
  }
  if (endSeconds !== null && durationSeconds > 0 && endSeconds > durationSeconds) {
    throw new Error(`O fim não pode passar da duração (${limit}).`);
  }
  const isWholeTrack = durationSeconds > 0 && endSeconds === durationSeconds;
  return {
    playbackStartSeconds: startSeconds,
    playbackEndSeconds: isWholeTrack ? null : endSeconds,
  };
}

export function effectivePlaybackStartSeconds(track: PlaybackWindowSource): number {
  const start = track.playbackStartSeconds ?? 0;
  const isOutside = track.durationSeconds > 0 && start >= track.durationSeconds;
  return start > 0 && !isOutside ? start : 0;
}

/** Fim definido pelo usuário antes do fim do arquivo, ou `null`. */
export function customPlaybackEndSeconds(track: PlaybackWindowSource): number | null {
  const end = track.playbackEndSeconds ?? null;
  if (end === null || end <= effectivePlaybackStartSeconds(track)) {
    return null;
  }
  return track.durationSeconds > 0 && end >= track.durationSeconds ? null : end;
}

export function clampToPlaybackWindow(track: PlaybackWindowSource, seconds: number): number {
  const fromStart = Math.max(effectivePlaybackStartSeconds(track), seconds);
  const end = customPlaybackEndSeconds(track) ?? track.durationSeconds;
  return end > 0 ? Math.min(end, fromStart) : fromStart;
}
