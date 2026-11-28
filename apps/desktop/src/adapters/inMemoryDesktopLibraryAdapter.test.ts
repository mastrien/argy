import { describe, expect, it } from "vitest";
import type { LibraryMediaItem } from "@/domain/mediaCategorization";
import { InMemoryDesktopLibraryAdapter } from "./inMemoryDesktopLibraryAdapter";

const SAMPLE_ITEMS: readonly LibraryMediaItem[] = [
  {
    id: "m1",
    title: "Midnight Focus",
    author: "Synth Lab",
    sourceUrl: "https://youtu.be/m1",
    sourceProvider: "youtube",
    durationSeconds: 245,
    category: "music",
    isCategoryManual: false,
    audioFormat: "mp3",
    bitrateKbps: 320,
    filePath: "C:/Argy/Audio/m1.mp3",
    coverArtPath: null,
    lastPositionSeconds: 0,
    createdAtEpochMs: 1_700_000_000_000,
  },
  {
    id: "p1",
    title: "Sistemas Distribuídos",
    author: "Argy Cast",
    sourceUrl: "https://drive.google.com/file/d/p1/view",
    sourceProvider: "google-drive",
    durationSeconds: 1850,
    category: "podcast",
    isCategoryManual: false,
    audioFormat: "opus",
    bitrateKbps: 160,
    filePath: "C:/Argy/Audio/p1.opus",
    coverArtPath: null,
    lastPositionSeconds: 0,
    createdAtEpochMs: 1_700_000_010_000,
  },
];

describe("InMemoryDesktopLibraryAdapter", () => {
  it("reclassifies item manually and removes cascaded playlist entries on delete", async () => {
    const adapter = new InMemoryDesktopLibraryAdapter({
      initialItems: SAMPLE_ITEMS,
    });

    const updated = await adapter.setLibraryItemCategory("p1", "music");
    expect(updated.category).toBe("music");
    expect(updated.isCategoryManual).toBe(true);

    const playlist = await adapter.createMusicPlaylist("Favoritas");
    await adapter.addItemToMusicPlaylist(playlist.id, "p1");
    expect(await adapter.listMusicPlaylistItems(playlist.id)).toHaveLength(1);

    await adapter.deleteLibraryItem("p1");
    expect(await adapter.listMusicPlaylistItems(playlist.id)).toHaveLength(0);
  });

  it("validates output directory when saving settings", async () => {
    const adapter = new InMemoryDesktopLibraryAdapter();
    await expect(
      adapter.saveDesktopSettings({
        outputDirectory: "   ",
        defaultAudioFormat: "flac",
        defaultBitrateKbps: 320,
      }),
    ).rejects.toThrow(/vazia/i);
  });

  it("enqueues YouTube download with temp video deletion and rejects non-video Drive", async () => {
    const adapter = new InMemoryDesktopLibraryAdapter();
    const [ytJob] = await adapter.enqueueMediaDownload({
      url: "https://youtu.be/demo1",
      audioFormat: "flac",
    });
    expect(ytJob?.stage).toBe("completed");
    expect(ytJob?.tempVideoDeleted).toBe(true);
    expect(await adapter.listDownloadJobEvents(ytJob!.id)).toHaveLength(5);
    expect(await adapter.listLibraryItems()).toHaveLength(1);

    const [driveCancelled] = await adapter.enqueueMediaDownload({
      url: "https://drive.google.com/file/d/non-video-file/view",
    });
    expect(driveCancelled?.stage).toBe("cancelled");
    expect(driveCancelled?.cancellationReason).toMatch(/não é um vídeo/i);
    expect(await adapter.listLibraryItems()).toHaveLength(1);
  });

  it("persists and clamps podcast playback position and rejects unknown ids", async () => {
    const adapter = new InMemoryDesktopLibraryAdapter({
      initialItems: SAMPLE_ITEMS,
    });

    const updated = await adapter.saveMediaPlaybackPosition("p1", 720);
    expect(updated.lastPositionSeconds).toBe(720);

    const clamped = await adapter.saveMediaPlaybackPosition("p1", 99_999);
    expect(clamped.lastPositionSeconds).toBe(1850);

    await expect(
      adapter.saveMediaPlaybackPosition("missing-id", 10),
    ).rejects.toThrow(/não encontrado/i);
  });
});
