import { act, renderHook } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { InMemoryDesktopLibraryAdapter } from "@/adapters/inMemoryDesktopLibraryAdapter";
import { buildPickerSampleTrack } from "@/components/library/pickerSampleTracks";
import type { LibraryMediaItem } from "@/domain/mediaCategorization";
import { useDesktopPlaybackController } from "./useDesktopPlaybackController";

const trimmed = (id: string, start: number, end: number | null): LibraryMediaItem => ({
  ...buildPickerSampleTrack(id, id),
  playbackStartSeconds: start,
  playbackEndSeconds: end,
});

const PLAYLIST = { id: "pl-1", name: "Cortes", trackCount: 2, createdAtEpochMs: 1 };

function renderController(items: readonly LibraryMediaItem[]) {
  const libraryPort = new InMemoryDesktopLibraryAdapter({ initialItems: items });
  return renderHook(
    (current: readonly LibraryMediaItem[]) =>
      useDesktopPlaybackController({ items: current, libraryPort }),
    { initialProps: items },
  );
}

type Controller = ReturnType<typeof renderController>["result"];
const dock = (result: Controller) => result.current.playerDockTrack!;

describe("useDesktopPlaybackController playback window", () => {
  it("starts at the defined start and keeps seeks inside the window", () => {
    const { result } = renderController([trimmed("a", 20, 150)]);

    act(() => result.current.playMediaItem(trimmed("a", 20, 150)));
    expect(dock(result).currentSeconds).toBe(20);
    expect(dock(result).startSeconds).toBe(20);

    act(() => result.current.seekToSeconds(5));
    expect(dock(result).currentSeconds).toBe(20);
    act(() => result.current.handleAudioTimeUpdate(3));
    expect(dock(result).currentSeconds).toBe(20);
  });

  it("advances when the defined end is reached and stops on the last track", () => {
    const tracks = [trimmed("a", 0, 50), trimmed("b", 10, 60)];
    const { result } = renderController(tracks);
    act(() => result.current.playPlaylist(PLAYLIST, tracks));

    act(() => result.current.handleAudioTimeUpdate(50));
    expect(dock(result).mediaId).toBe("b");
    expect(dock(result).currentSeconds).toBe(10);

    act(() => result.current.handleAudioTimeUpdate(60));
    expect(dock(result).isPlaying).toBe(false);
    expect(dock(result).currentSeconds).toBe(60);

    act(() => result.current.togglePlayPause());
    expect(dock(result).isPlaying).toBe(true);
    expect(dock(result).currentSeconds).toBe(10);
  });

  it("applies a window edited while the track is loaded", () => {
    const { result, rerender } = renderController([trimmed("a", 0, null)]);
    act(() => result.current.playMediaItem(trimmed("a", 0, null)));
    act(() => result.current.handleAudioTimeUpdate(100));
    act(() => result.current.togglePlayPause());

    rerender([trimmed("a", 0, 40)]);
    expect(dock(result).currentSeconds).toBe(40);

    rerender([trimmed("a", 70, null)]);
    expect(dock(result).currentSeconds).toBe(70);
  });
});
