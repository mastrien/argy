export const DEFAULT_PLAYER_VOLUME = 1;
export const PLAYER_VOLUME_STORAGE_KEY = "argy.desktop.playerVolume";
export const PLAYER_MUTED_STORAGE_KEY = "argy.desktop.playerMuted";

export interface PlayerVolumeState {
  volume: number;
  isMuted: boolean;
  lastNonZeroVolume: number;
}

export function clampPlayerVolume(rawVolume: number): number {
  if (!Number.isFinite(rawVolume)) {
    return DEFAULT_PLAYER_VOLUME;
  }
  const bounded = Math.min(1, Math.max(0, rawVolume));
  return Math.round(bounded * 100) / 100;
}

export function createPlayerVolumeState(
  volume: number = DEFAULT_PLAYER_VOLUME,
  isMuted = false,
): PlayerVolumeState {
  const clamped = clampPlayerVolume(volume);
  if (clamped === 0) {
    return {
      volume: 0,
      isMuted: true,
      lastNonZeroVolume: DEFAULT_PLAYER_VOLUME,
    };
  }
  return {
    volume: clamped,
    isMuted,
    lastNonZeroVolume: clamped,
  };
}

export function setPlayerVolumeLevel(
  state: PlayerVolumeState,
  nextVolume: number,
): PlayerVolumeState {
  const clamped = clampPlayerVolume(nextVolume);
  if (clamped === 0) {
    return {
      volume: 0,
      isMuted: true,
      lastNonZeroVolume:
        state.lastNonZeroVolume > 0
          ? state.lastNonZeroVolume
          : DEFAULT_PLAYER_VOLUME,
    };
  }
  return {
    volume: clamped,
    isMuted: false,
    lastNonZeroVolume: clamped,
  };
}

export function togglePlayerMute(state: PlayerVolumeState): PlayerVolumeState {
  const currentlyMuted = state.isMuted || state.volume === 0;
  if (currentlyMuted) {
    const restored =
      state.lastNonZeroVolume > 0
        ? clampPlayerVolume(state.lastNonZeroVolume)
        : DEFAULT_PLAYER_VOLUME;
    return {
      volume: restored,
      isMuted: false,
      lastNonZeroVolume: restored,
    };
  }
  return {
    volume: state.volume,
    isMuted: true,
    lastNonZeroVolume: state.volume,
  };
}

export function resolveEffectiveAudioVolume(state: PlayerVolumeState): number {
  return state.isMuted ? 0 : clampPlayerVolume(state.volume);
}

export function playerVolumePercent(volume: number, isMuted = false): number {
  if (isMuted) {
    return 0;
  }
  return Math.round(clampPlayerVolume(volume) * 100);
}

export function parseStoredPlayerVolumeState(
  rawVolume: string | null,
  rawMuted: string | null,
): PlayerVolumeState {
  const parsedVolume =
    rawVolume !== null && rawVolume.trim() !== ""
      ? Number(rawVolume)
      : DEFAULT_PLAYER_VOLUME;
  const isMuted = rawMuted === "true";
  return createPlayerVolumeState(parsedVolume, isMuted);
}
