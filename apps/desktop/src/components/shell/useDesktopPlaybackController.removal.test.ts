import { act, renderHook } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import { InMemoryDesktopLibraryAdapter } from "@/adapters/inMemoryDesktopLibraryAdapter";
import { buildPickerSampleTrack } from "@/components/library/pickerSampleTracks";
import type { LibraryMediaItem } from "@/domain/mediaCategorization";
import { useDesktopPlaybackController } from "./useDesktopPlaybackController";

const SONG = buildPickerSampleTrack("a", "A");
const EPISODE: LibraryMediaItem = {
  ...buildPickerSampleTrack("b", "B", "podcast"),
  durationSeconds: 2000,
  lastPositionSeconds: 30,
  playbackEndSeconds: 90,
};
const NEXT = buildPickerSampleTrack("c", "C");
const PLAYLIST = { id: "pl", name: "Fila", trackCount: 3, createdAtEpochMs: 1 };

function playAt120(items: readonly LibraryMediaItem[]) {
  const libraryPort = new InMemoryDesktopLibraryAdapter({ initialItems: items });
  const save = vi.spyOn(libraryPort, "saveMediaPlaybackPosition");
  const hook = renderHook(
    (current: readonly LibraryMediaItem[]) =>
      useDesktopPlaybackController({ items: current, libraryPort }),
    { initialProps: items },
  );
  act(() => hook.result.current.playPlaylist(PLAYLIST, items));
  act(() => hook.result.current.handleAudioTimeUpdate(120));
  return { ...hook, save };
}

describe("useDesktopPlaybackController removing the playing track", () => {
  it("starts the next one from its own saved position, without overwriting it", () => {
    const { result, rerender, save } = playAt120([SONG, EPISODE, NEXT]);

    rerender([EPISODE, NEXT]);

    expect(result.current.playerDockTrack).toMatchObject({
      mediaId: "b",
      currentSeconds: 30,
      isPlaying: true,
    });
    expect(save).not.toHaveBeenCalled();
  });

  it("keeps the position when another queued track is removed", () => {
    const { result, rerender } = playAt120([SONG, EPISODE, NEXT]);

    rerender([SONG, EPISODE]);

    expect(result.current.playerDockTrack).toMatchObject({ mediaId: "a", currentSeconds: 120 });
  });

  it("stops and rewinds when nothing is left", () => {
    const { result, rerender } = playAt120([SONG]);

    rerender([]);

    expect(result.current.playerDockTrack).toBeUndefined();
    act(() => result.current.playMediaItem(SONG));
    expect(result.current.playerDockTrack?.currentSeconds).toBe(0);
  });
});
