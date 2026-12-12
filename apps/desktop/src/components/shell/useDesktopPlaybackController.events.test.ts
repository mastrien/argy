import { act, renderHook } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { InMemoryDesktopLibraryAdapter } from "@/adapters/inMemoryDesktopLibraryAdapter";
import { InMemoryPlaybackInteractionAdapter } from "@/adapters/playbackInteractionAdapters";
import { buildPickerSampleTrack } from "@/components/library/pickerSampleTracks";
import type { LibraryMediaItem } from "@/domain/mediaCategorization";
import { useDesktopPlaybackController } from "./useDesktopPlaybackController";

const track = (id: string): LibraryMediaItem => ({
  ...buildPickerSampleTrack(id, id),
  durationSeconds: 3,
});
const A = track("a");
const B = track("b");
const C = track("c");
const PLAYLIST = { id: "pl", name: "Fila", trackCount: 3, createdAtEpochMs: 1 };

function renderController() {
  const items: readonly LibraryMediaItem[] = [A, B, C];
  const libraryPort = new InMemoryDesktopLibraryAdapter({ initialItems: items });
  const interactionPort = new InMemoryPlaybackInteractionAdapter();
  const hook = renderHook(
    (current: readonly LibraryMediaItem[]) =>
      useDesktopPlaybackController({ items: current, libraryPort, interactionPort }),
    { initialProps: items },
  );
  const recorded = async () => {
    await act(async () => {});
    return interactionPort.events.map((event) => `${event.eventType}:${event.mediaId}`);
  };
  return { ...hook, recorded, interactionPort };
}

describe("useDesktopPlaybackController interaction events", () => {
  afterEach(() => vi.useRealTimers());

  it("records each user action on the queue", async () => {
    const { result, rerender, recorded } = renderController();

    act(() => result.current.playPlaylist(PLAYLIST, [A, B, C]));
    act(() => result.current.stepQueue("next"));
    act(() => result.current.stepQueue("previous"));
    act(() => result.current.selectQueuedTrack(C));
    act(() => result.current.enqueueMediaItem(A, "next"));
    act(() => result.current.enqueueMediaItem(B, "end"));
    act(() => result.current.removeQueuedTrack("b"));
    rerender([A, B]);

    expect(await recorded()).toEqual([
      "user_started:a",
      "skipped_next:a",
      "skipped_previous:b",
      "switched_track:a",
      "user_started:c",
      "queued_play_next:a",
      "queued_end:b",
      "removed_from_queue:b",
      "removed_from_queue:c",
    ]);
  });

  it("records a single track chosen from the library", async () => {
    const { result, recorded } = renderController();

    act(() => result.current.playMediaItem(A));
    act(() => result.current.playMediaItem(B));

    expect(await recorded()).toEqual(["user_started:a", "switched_track:a", "user_started:b"]);
  });

  it("records completion and automatic advance, with the time heard", async () => {
    vi.useFakeTimers({ now: new Date(2026, 11, 13, 10) });
    const { result, recorded, interactionPort } = renderController();
    act(() => result.current.playPlaylist(PLAYLIST, [A, B]));

    for (let second = 0; second < 3; second += 1) {
      await act(() => vi.advanceTimersByTimeAsync(1000));
    }

    expect(await recorded()).toEqual(["user_started:a", "completed:a", "auto_advanced:b"]);
    expect(interactionPort.events[1]).toMatchObject({ completionRatio: 1, positionSeconds: 3 });
    expect(interactionPort.events[1]!.listenedMs).toBeGreaterThanOrEqual(2000);
  });

  it("opens a new session when a finished track is played again", async () => {
    const { result, recorded } = renderController();
    act(() => result.current.playMediaItem(A));
    act(() => result.current.handleAudioEnded());
    act(() => result.current.togglePlayPause());
    act(() => result.current.playMediaItem(B));

    expect(await recorded()).toEqual([
      "user_started:a",
      "completed:a",
      "switched_track:a",
      "user_started:b",
    ]);
  });

  it("keeps playing when an event cannot be stored", async () => {
    const warn = vi.spyOn(console, "warn").mockImplementation(() => undefined);
    const { result, interactionPort } = renderController();
    vi.spyOn(interactionPort, "recordEvent").mockRejectedValue(new Error("disco cheio"));

    await act(async () => result.current.playMediaItem(A));

    expect(result.current.playerDockTrack?.isPlaying).toBe(true);
    expect(warn).toHaveBeenCalled();
    warn.mockRestore();
  });
});
