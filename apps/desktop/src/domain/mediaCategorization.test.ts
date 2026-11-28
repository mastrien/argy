import { describe, expect, it } from "vitest";
import {
  classifyMediaCategoryByDuration,
  filterLibraryMediaItems,
  type LibraryMediaItem,
  PODCAST_DURATION_THRESHOLD_SECONDS,
} from "./mediaCategorization";

function makeMediaItem(
  overrides: Partial<LibraryMediaItem>,
): LibraryMediaItem {
  return {
    id: "item-1",
    title: "Faixa Padrão",
    author: "Canal Padrão",
    sourceUrl: "https://youtu.be/demo",
    sourceProvider: "youtube",
    durationSeconds: 180,
    category: "music",
    isCategoryManual: false,
    audioFormat: "mp3",
    bitrateKbps: 320,
    filePath: "C:/Argy/demo.mp3",
    coverArtPath: null,
    lastPositionSeconds: 0,
    createdAtEpochMs: 1_700_000_000_000,
    ...overrides,
  };
}

describe("mediaCategorization", () => {
  it("classifies strictly over 1200 seconds as podcast and up to 1200 as music", () => {
    expect(classifyMediaCategoryByDuration(0)).toBe("music");
    expect(classifyMediaCategoryByDuration(Number.NaN)).toBe("music");
    expect(
      classifyMediaCategoryByDuration(PODCAST_DURATION_THRESHOLD_SECONDS),
    ).toBe("music");
    expect(
      classifyMediaCategoryByDuration(PODCAST_DURATION_THRESHOLD_SECONDS + 1),
    ).toBe("podcast");
  });

  it("filters items by category and case-insensitive title or author query", () => {
    const items = [
      makeMediaItem({
        id: "1",
        title: "Synthwave Sunset",
        author: "Neon Drive",
        category: "music",
      }),
      makeMediaItem({
        id: "2",
        title: "Engenharia de Sistemas",
        author: "Podcast Tech",
        durationSeconds: 2400,
        category: "podcast",
      }),
    ];

    expect(
      filterLibraryMediaItems(items, {
        categoryFilter: "podcast",
        searchQuery: "",
      }).map((i) => i.id),
    ).toEqual(["2"]);

    expect(
      filterLibraryMediaItems(items, {
        categoryFilter: "all",
        searchQuery: "neon",
      }).map((i) => i.id),
    ).toEqual(["1"]);
  });
});
