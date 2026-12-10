import type { LibraryMediaItem, MediaCategory } from "@/domain/mediaCategorization";

/** Faixas fictícias para as stories e os testes do seletor. */
export function buildPickerSampleTrack(
  id: string,
  title: string,
  category: MediaCategory = "music",
): LibraryMediaItem {
  return {
    id,
    title,
    author: "Studio North",
    sourceUrl: `https://youtu.be/${id}`,
    sourceProvider: "youtube",
    durationSeconds: 215,
    category,
    isCategoryManual: false,
    audioFormat: "mp3",
    bitrateKbps: 320,
    filePath: `C:/Argy/${id}.mp3`,
    coverArtPath: null,
    lastPositionSeconds: 0,
    createdAtEpochMs: 100,
  };
}
