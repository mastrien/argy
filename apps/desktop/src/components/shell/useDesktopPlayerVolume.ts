import { useCallback, useEffect, useState } from "react";
import {
  PLAYER_MUTED_STORAGE_KEY,
  PLAYER_VOLUME_STORAGE_KEY,
  type PlayerVolumeState,
  createPlayerVolumeState,
  parseStoredPlayerVolumeState,
  resolveEffectiveAudioVolume,
  setPlayerVolumeLevel,
  togglePlayerMute,
} from "@/domain/playerVolume";

function readStoredPlayerVolume(): PlayerVolumeState {
  if (typeof window === "undefined") {
    return createPlayerVolumeState();
  }
  try {
    return parseStoredPlayerVolumeState(
      window.localStorage.getItem(PLAYER_VOLUME_STORAGE_KEY),
      window.localStorage.getItem(PLAYER_MUTED_STORAGE_KEY),
    );
  } catch {
    return createPlayerVolumeState();
  }
}

export function useDesktopPlayerVolume() {
  const [state, setState] = useState<PlayerVolumeState>(readStoredPlayerVolume);

  useEffect(() => {
    if (typeof window === "undefined") {
      return;
    }
    // Guarda o último volume audível para que desmutar após reiniciar o restaure.
    const volumeToStore = state.isMuted
      ? state.lastNonZeroVolume
      : state.volume;
    try {
      window.localStorage.setItem(
        PLAYER_VOLUME_STORAGE_KEY,
        String(volumeToStore),
      );
      window.localStorage.setItem(
        PLAYER_MUTED_STORAGE_KEY,
        String(state.isMuted),
      );
    } catch {
      // Ambientes sem permissão de storage mantêm o volume apenas em memória.
    }
  }, [state]);

  const setVolume = useCallback((nextVolume: number) => {
    setState((current) => setPlayerVolumeLevel(current, nextVolume));
  }, []);

  const toggleMute = useCallback(() => {
    setState((current) => togglePlayerMute(current));
  }, []);

  return {
    volume: state.volume,
    effectiveVolume: resolveEffectiveAudioVolume(state),
    isMuted: state.isMuted,
    setVolume,
    toggleMute,
  };
}
