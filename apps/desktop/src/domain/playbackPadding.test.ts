import { describe, expect, it } from "vitest";
import {
  clampToPlaybackWindow,
  customPlaybackEndSeconds,
  effectivePlaybackStartSeconds,
  formatPlaybackPaddingField,
  parsePlaybackTimestampSeconds,
  validatePlaybackPadding,
} from "./playbackPadding";

const track = (start: number, end: number | null, duration = 200) => ({
  durationSeconds: duration,
  playbackStartSeconds: start,
  playbackEndSeconds: end,
});

describe("playbackPadding", () => {
  it.each([
    ["", null],
    [" 10 ", 10],
    ["3:22", 202],
    ["1:00:05", 3605],
  ])("parses %o", (text, seconds) => {
    expect(parsePlaybackTimestampSeconds(text)).toBe(seconds);
  });

  it.each(["abc", "-3", "1:60", "1:2", "1.5"])("rejects %o", (text) => {
    expect(() => parsePlaybackTimestampSeconds(text)).toThrow("mm:ss");
  });

  it("formats only a defined, non zero instant", () => {
    expect(formatPlaybackPaddingField(null)).toBe("");
    expect(formatPlaybackPaddingField(0)).toBe("");
    expect(parsePlaybackTimestampSeconds(formatPlaybackPaddingField(75))).toBe(75);
  });

  it("validates the window against the duration", () => {
    expect(() => validatePlaybackPadding(200, null, 200)).toThrow("início");
    expect(() => validatePlaybackPadding(10, 10, 200)).toThrow("maior que o início");
    expect(() => validatePlaybackPadding(0, 201, 200)).toThrow("passar da duração");
    expect(validatePlaybackPadding(5, 200, 200)).toEqual({
      playbackStartSeconds: 5,
      playbackEndSeconds: null,
    });
    expect(validatePlaybackPadding(5, 900, 0).playbackEndSeconds).toBe(900);
  });

  it("ignores a stored window that no longer fits the track", () => {
    expect(effectivePlaybackStartSeconds(track(300, null))).toBe(0);
    expect(effectivePlaybackStartSeconds(track(20, null))).toBe(20);
    expect(customPlaybackEndSeconds(track(50, 40))).toBeNull();
    expect(customPlaybackEndSeconds(track(0, 200))).toBeNull();
    expect(customPlaybackEndSeconds(track(10, 150))).toBe(150);
  });

  it("clamps positions into the window", () => {
    expect(clampToPlaybackWindow(track(20, 150), 3)).toBe(20);
    expect(clampToPlaybackWindow(track(20, 150), 90)).toBe(90);
    expect(clampToPlaybackWindow(track(20, 150), 190)).toBe(150);
    expect(clampToPlaybackWindow(track(0, null), 999)).toBe(200);
    expect(clampToPlaybackWindow(track(0, null, 0), 999)).toBe(999);
  });
});
