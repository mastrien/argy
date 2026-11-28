export const PODCAST_DURATION_THRESHOLD_SECONDS = 1200;

export type MediaCategory = "music" | "podcast";

export type AudioOutputFormat = "mp3" | "m4a" | "opus" | "flac";

export type AudioBitrateKbps = 128 | 160 | 192 | 256 | 320;

export type MediaSourceProvider = "youtube" | "google-drive";

export const SUPPORTED_AUDIO_FORMATS: readonly AudioOutputFormat[] = [
  "mp3",
  "m4a",
  "opus",
  "flac",
];

export const SUPPORTED_AUDIO_BITRATES: readonly AudioBitrateKbps[] = [
  128,
  160,
  192,
  256,
  320,
];

export interface LibraryMediaItem {
  id: string;
  title: string;
  author: string;
  sourceUrl: string;
  sourceProvider: MediaSourceProvider;
  durationSeconds: number;
  category: MediaCategory;
  isCategoryManual: boolean;
  audioFormat: AudioOutputFormat;
  bitrateKbps: number;
  filePath: string;
  coverArtPath: string | null;
  lastPositionSeconds: number;
  createdAtEpochMs: number;
}

export interface PlaylistSummary {
  id: string;
  name: string;
  trackCount: number;
  createdAtEpochMs: number;
}

export interface DesktopAppSettings {
  outputDirectory: string;
  defaultAudioFormat: AudioOutputFormat;
  defaultBitrateKbps: AudioBitrateKbps;
}

export function classifyMediaCategoryByDuration(
  durationSeconds: number,
): MediaCategory {
  if (!Number.isFinite(durationSeconds) || durationSeconds <= PODCAST_DURATION_THRESHOLD_SECONDS) {
    return "music";
  }
  return "podcast";
}

export function filterLibraryMediaItems(
  items: readonly LibraryMediaItem[],
  options: { categoryFilter: "all" | MediaCategory; searchQuery: string },
): LibraryMediaItem[] {
  const normalizedQuery = options.searchQuery.trim().toLowerCase();

  return items.filter((item) => {
    if (
      options.categoryFilter !== "all" &&
      item.category !== options.categoryFilter
    ) {
      return false;
    }
    if (normalizedQuery.length === 0) {
      return true;
    }
    return (
      item.title.toLowerCase().includes(normalizedQuery) ||
      item.author.toLowerCase().includes(normalizedQuery)
    );
  });
}
