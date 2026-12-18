import { describe, expect, it } from "vitest";
import {
  DEFAULT_PLAYER_VOLUME,
  clampPlayerVolume,
  createPlayerVolumeState,
  parseStoredPlayerVolumeState,
  playerVolumePercent,
  resolveEffectiveAudioVolume,
  setPlayerVolumeLevel,
  togglePlayerMute,
} from "./playerVolume";

describe("playerVolume", () => {
  it("clamps volume between 0 and 1 and rounds to integer percentages", () => {
    expect(clampPlayerVolume(-0.5)).toBe(0);
    expect(clampPlayerVolume(1.8)).toBe(1);
    expect(clampPlayerVolume(0.334)).toBe(0.33);
    expect(clampPlayerVolume(0.336)).toBe(0.34);
    expect(clampPlayerVolume(Number.NaN)).toBe(DEFAULT_PLAYER_VOLUME);
    expect(clampPlayerVolume(Number.POSITIVE_INFINITY)).toBe(
      DEFAULT_PLAYER_VOLUME,
    );
  });

  it("treats zero initial volume as muted while keeping default restore volume", () => {
    const state = createPlayerVolumeState(0, false);

    expect(state).toEqual({
      volume: 0,
      isMuted: true,
      lastNonZeroVolume: DEFAULT_PLAYER_VOLUME,
    });
    expect(resolveEffectiveAudioVolume(state)).toBe(0);
  });

  it("preserves last non-zero volume across mute and drag-to-zero cycles", () => {
    const initial = createPlayerVolumeState(0.65, false);

    const muted = togglePlayerMute(initial);
    expect(muted.isMuted).toBe(true);
    expect(resolveEffectiveAudioVolume(muted)).toBe(0);
    expect(muted.lastNonZeroVolume).toBe(0.65);

    const restored = togglePlayerMute(muted);
    expect(restored.isMuted).toBe(false);
    expect(restored.volume).toBe(0.65);

    const draggedToZero = setPlayerVolumeLevel(restored, 0);
    expect(draggedToZero.isMuted).toBe(true);
    expect(draggedToZero.volume).toBe(0);
    expect(draggedToZero.lastNonZeroVolume).toBe(0.65);

    const unmutedAfterZero = togglePlayerMute(draggedToZero);
    expect(unmutedAfterZero.isMuted).toBe(false);
    expect(unmutedAfterZero.volume).toBe(0.65);
  });

  it("unmutes automatically when setting a positive volume while muted", () => {
    const muted = createPlayerVolumeState(0.8, true);
    const updated = setPlayerVolumeLevel(muted, 0.35);

    expect(updated).toEqual({
      volume: 0.35,
      isMuted: false,
      lastNonZeroVolume: 0.35,
    });
  });

  it("computes effective percentage considering mute state", () => {
    expect(playerVolumePercent(0.72, false)).toBe(72);
    expect(playerVolumePercent(0.72, true)).toBe(0);
    expect(playerVolumePercent(0, false)).toBe(0);
  });

  it("parses persisted values safely and falls back on malformed storage", () => {
    expect(parseStoredPlayerVolumeState("0.42", "false")).toEqual({
      volume: 0.42,
      isMuted: false,
      lastNonZeroVolume: 0.42,
    });
    expect(parseStoredPlayerVolumeState("0.42", "true")).toEqual({
      volume: 0.42,
      isMuted: true,
      lastNonZeroVolume: 0.42,
    });
    expect(parseStoredPlayerVolumeState(null, null)).toEqual({
      volume: 1,
      isMuted: false,
      lastNonZeroVolume: 1,
    });
    expect(parseStoredPlayerVolumeState("   ", "invalid")).toEqual({
      volume: 1,
      isMuted: false,
      lastNonZeroVolume: 1,
    });
    expect(parseStoredPlayerVolumeState("not-a-number", "false")).toEqual({
      volume: 1,
      isMuted: false,
      lastNonZeroVolume: 1,
    });
  });
});
