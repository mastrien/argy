export const PODCAST_DURATION_THRESHOLD_SECONDS = 1200;

export type MediaCategory = "music" | "podcast";

export type AudioOutputFormat = "mp3" | "m4a" | "opus" | "flac";

export type AudioBitrateKbps = 128 | 160 | 192 | 256 | 320;

export type MediaSourceProvider = "youtube" | "google-drive";

export type DesktopAccentColor =
  | "pink"
  | "green"
  | "orange"
  | "yellow"
  | "red"
  | "blue"
  | "purple";

export interface DesktopAccentColorOption {
  readonly id: DesktopAccentColor;
  readonly label: string;
  readonly swatchHex: string;
}

export const SUPPORTED_ACCENT_COLORS: readonly DesktopAccentColorOption[] = [
  { id: "pink", label: "Rosa", swatchHex: "#ec4899" },
  { id: "green", label: "Verde", swatchHex: "#10b981" },
  { id: "orange", label: "Laranja", swatchHex: "#f97316" },
  { id: "yellow", label: "Amarelo", swatchHex: "#eab308" },
  { id: "red", label: "Vermelho", swatchHex: "#ef4444" },
  { id: "blue", label: "Azul", swatchHex: "#3b82f6" },
  { id: "purple", label: "Roxo", swatchHex: "#a855f7" },
];

export function isValidDesktopAccentColor(
  value: string,
): value is DesktopAccentColor {
  return SUPPORTED_ACCENT_COLORS.some((option) => option.id === value);
}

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

export const MAX_METADATA_FIELD_CHARS = 300;

export interface MediaMetadataInput {
  title: string;
  author: string;
  playbackStartSeconds: number;
  playbackEndSeconds: number | null;
}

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
  playbackStartSeconds?: number;
  playbackEndSeconds?: number | null;
  createdAtEpochMs: number;
}

export interface PlaylistCoverTile {
  coverArtPath: string | null;
  category: MediaCategory;
}

export interface PlaylistSummary {
  /** Capas das 4 primeiras faixas, para o mosaico. */
  previewCovers?: readonly PlaylistCoverTile[];
  id: string;
  name: string;
  trackCount: number;
  createdAtEpochMs: number;
}

export interface DesktopAppSettings {
  outputDirectory: string;
  defaultAudioFormat: AudioOutputFormat;
  defaultBitrateKbps: AudioBitrateKbps;
  accentColor?: DesktopAccentColor;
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
