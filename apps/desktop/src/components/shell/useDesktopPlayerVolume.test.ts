import { act, renderHook } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import {
  PLAYER_MUTED_STORAGE_KEY,
  PLAYER_VOLUME_STORAGE_KEY,
} from "@/domain/playerVolume";
import { useDesktopPlayerVolume } from "./useDesktopPlayerVolume";

describe("useDesktopPlayerVolume", () => {
  beforeEach(() => {
    window.localStorage.clear();
  });

  afterEach(() => {
    vi.restoreAllMocks();
  });

  it("defaults to 100% unmuted and persists changes to localStorage", () => {
    const { result } = renderHook(() => useDesktopPlayerVolume());

    expect(result.current.effectiveVolume).toBe(1);
    expect(result.current.isMuted).toBe(false);

    act(() => {
      result.current.setVolume(0.45);
    });

    expect(result.current.effectiveVolume).toBe(0.45);
    expect(result.current.isMuted).toBe(false);
    expect(window.localStorage.getItem(PLAYER_VOLUME_STORAGE_KEY)).toBe("0.45");
    expect(window.localStorage.getItem(PLAYER_MUTED_STORAGE_KEY)).toBe("false");
  });

  it("restores saved muted volume across mounts and unmutes back to previous level", () => {
    const first = renderHook(() => useDesktopPlayerVolume());
    act(() => {
      first.result.current.setVolume(0.6);
    });
    act(() => {
      first.result.current.toggleMute();
    });
    expect(first.result.current.isMuted).toBe(true);
    expect(first.result.current.effectiveVolume).toBe(0);
    first.unmount();

    const second = renderHook(() => useDesktopPlayerVolume());
    expect(second.result.current.isMuted).toBe(true);
    expect(second.result.current.effectiveVolume).toBe(0);

    act(() => {
      second.result.current.toggleMute();
    });
    expect(second.result.current.isMuted).toBe(false);
    expect(second.result.current.effectiveVolume).toBe(0.6);
  });

  it("keeps last audible level when dragged to zero and reloaded", () => {
    const first = renderHook(() => useDesktopPlayerVolume());
    act(() => {
      first.result.current.setVolume(0.7);
    });
    act(() => {
      first.result.current.setVolume(0);
    });
    expect(first.result.current.isMuted).toBe(true);
    expect(window.localStorage.getItem(PLAYER_VOLUME_STORAGE_KEY)).toBe("0.7");
    expect(window.localStorage.getItem(PLAYER_MUTED_STORAGE_KEY)).toBe("true");
    first.unmount();

    const second = renderHook(() => useDesktopPlayerVolume());
    expect(second.result.current.isMuted).toBe(true);
    act(() => {
      second.result.current.toggleMute();
    });
    expect(second.result.current.effectiveVolume).toBe(0.7);
  });

  it("falls back safely when localStorage throws", () => {
    vi.spyOn(Storage.prototype, "getItem").mockImplementation(() => {
      throw new Error("storage blocked");
    });
    vi.spyOn(Storage.prototype, "setItem").mockImplementation(() => {
      throw new Error("storage blocked");
    });

    const { result } = renderHook(() => useDesktopPlayerVolume());
    expect(result.current.effectiveVolume).toBe(1);

    act(() => {
      result.current.setVolume(0.3);
    });
    expect(result.current.effectiveVolume).toBe(0.3);
  });
});
