import { act, renderHook } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { InMemoryListeningStatsAdapter } from "@/adapters/inMemoryListeningStatsAdapter";
import { buildPickerSampleTrack } from "@/components/library/pickerSampleTracks";
import { useListeningTimeTracker } from "./useListeningTimeTracker";

const TRACK = buildPickerSampleTrack("a", "A");

describe("useListeningTimeTracker", () => {
  beforeEach(() => vi.useFakeTimers({ now: new Date(2026, 11, 11, 10) }));
  afterEach(() => vi.useRealTimers());

  it("writes on pause, on request and when the app goes away", async () => {
    const statsPort = new InMemoryListeningStatsAdapter();
    const { result, rerender, unmount } = renderHook(
      (props: { isPlaying: boolean; currentSeconds: number }) =>
        useListeningTimeTracker({ statsPort, track: TRACK, ...props }),
      { initialProps: { isPlaying: true, currentSeconds: 0 } },
    );
    const advance = (isPlaying: boolean, currentSeconds: number) => {
      vi.advanceTimersByTime(1000);
      rerender({ isPlaying, currentSeconds });
    };
    const total = async () =>
      (await statsPort.listListening(null)).reduce((sum, r) => sum + r.listenedMs, 0);

    advance(true, 1);
    advance(false, 1);
    await act(() => result.current());
    expect(await total()).toBe(2000);

    advance(true, 1);
    advance(true, 2);
    await act(async () => {
      window.dispatchEvent(new Event("pagehide"));
    });
    expect(await total()).toBe(3000);

    advance(true, 3);
    await act(async () => unmount());
    expect(await total()).toBe(4000);
  });

  it("keeps playing when a write fails", async () => {
    const statsPort = new InMemoryListeningStatsAdapter();
    vi.spyOn(statsPort, "addListening").mockRejectedValueOnce(new Error("disco cheio"));
    const warn = vi.spyOn(console, "warn").mockImplementation(() => undefined);
    const { result, rerender } = renderHook(
      (currentSeconds: number) =>
        useListeningTimeTracker({ statsPort, track: TRACK, isPlaying: true, currentSeconds }),
      { initialProps: 0 },
    );
    for (const second of [1, 2]) {
      vi.advanceTimersByTime(1000);
      rerender(second);
      await act(() => result.current());
    }

    expect(await statsPort.listListening(null)).toHaveLength(1);
    expect(warn).toHaveBeenCalledTimes(1);
    warn.mockRestore();
  });
});
