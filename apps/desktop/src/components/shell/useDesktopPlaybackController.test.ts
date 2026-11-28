import { act, renderHook, waitFor } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import { InMemoryDesktopLibraryAdapter } from "@/adapters/inMemoryDesktopLibraryAdapter";
import type { LibraryMediaItem } from "@/domain/mediaCategorization";
import { useDesktopPlaybackController } from "./useDesktopPlaybackController";

const SAMPLE_MUSIC_1: LibraryMediaItem = {
  id: "m1",
  title: "Faixa A",
  author: "Banda X",
  sourceUrl: "https://youtu.be/m1",
  sourceProvider: "youtube",
  durationSeconds: 180,
  category: "music",
  isCategoryManual: false,
  audioFormat: "mp3",
  bitrateKbps: 320,
  filePath: "C:/Argy/m1.mp3",
  coverArtPath: null,
  lastPositionSeconds: 0,
  createdAtEpochMs: 100,
};

const SAMPLE_MUSIC_2: LibraryMediaItem = {
  ...SAMPLE_MUSIC_1,
  id: "m2",
  title: "Faixa B",
  filePath: "C:/Argy/m2.mp3",
};

const SAMPLE_PODCAST: LibraryMediaItem = {
  id: "p1",
  title: "Podcast Arquitetura",
  author: "Argy Cast",
  sourceUrl: "https://drive.google.com/file/d/p1/view",
  sourceProvider: "google-drive",
  durationSeconds: 2400,
  category: "podcast",
  isCategoryManual: false,
  audioFormat: "opus",
  bitrateKbps: 160,
  filePath: "C:/Argy/p1.opus",
  coverArtPath: null,
  lastPositionSeconds: 615,
  createdAtEpochMs: 200,
};

describe("useDesktopPlaybackController", () => {
  it("resumes podcasts from saved position, skips +/-15s/30s, changes rate, and persists to port", async () => {
    const adapter = new InMemoryDesktopLibraryAdapter({
      initialItems: [SAMPLE_MUSIC_1, SAMPLE_PODCAST],
    });
    const saveSpy = vi.spyOn(adapter, "saveMediaPlaybackPosition");
    const onItemPositionPersisted = vi.fn();

    const { result } = renderHook(() =>
      useDesktopPlaybackController({
        items: [SAMPLE_MUSIC_1, SAMPLE_PODCAST],
        libraryPort: adapter,
        onItemPositionPersisted,
      }),
    );

    act(() => {
      result.current.playMediaItem(SAMPLE_PODCAST);
    });

    expect(result.current.playerDockTrack?.title).toBe("Podcast Arquitetura");
    expect(result.current.playerDockTrack?.currentSeconds).toBe(615);
    expect(result.current.playerDockTrack?.playbackRate).toBe(1);

    await act(async () => {
      result.current.changePodcastPlaybackRate(1.75);
      result.current.skipPodcastSeconds(30);
    });

    expect(result.current.playerDockTrack?.playbackRate).toBe(1.75);
    expect(result.current.playerDockTrack?.currentSeconds).toBe(645);

    await waitFor(() => {
      expect(saveSpy).toHaveBeenCalledWith("p1", 645);
      expect(onItemPositionPersisted).toHaveBeenCalled();
    });

    await act(async () => {
      result.current.skipPodcastSeconds(-15);
    });
    expect(result.current.playerDockTrack?.currentSeconds).toBe(630);
  });

  it("plays a music playlist queue, toggles shuffle, steps next, and removes queued tracks", () => {
    const adapter = new InMemoryDesktopLibraryAdapter({
      initialItems: [SAMPLE_MUSIC_1, SAMPLE_MUSIC_2],
    });

    const { result } = renderHook(() =>
      useDesktopPlaybackController({
        items: [SAMPLE_MUSIC_1, SAMPLE_MUSIC_2],
        libraryPort: adapter,
      }),
    );

    act(() => {
      result.current.playPlaylist(
        { id: "pl-1", name: "Foco Noturno", trackCount: 2, createdAtEpochMs: 1 },
        [SAMPLE_MUSIC_1, SAMPLE_MUSIC_2],
      );
    });

    expect(result.current.playerDockTrack?.title).toBe("Faixa A");
    expect(result.current.playerDockTrack?.activePlaylistName).toBe("Foco Noturno");
    expect(result.current.playerDockTrack?.canNext).toBe(true);

    act(() => {
      result.current.stepQueue("next");
    });
    expect(result.current.playerDockTrack?.title).toBe("Faixa B");

    act(() => {
      result.current.toggleShuffle();
    });
    expect(result.current.shuffleEnabled).toBe(true);
    expect(result.current.playerDockTrack?.title).toBe("Faixa B");

    act(() => {
      result.current.removeQueuedTrack("m2");
    });
    expect(result.current.playerDockTrack?.title).toBe("Faixa A");
  });
});
