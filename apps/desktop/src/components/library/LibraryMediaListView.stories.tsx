import type { Meta, StoryObj } from "@storybook/react";
import type { LibraryMediaItem, PlaylistSummary } from "@/domain/mediaCategorization";
import { LibraryMediaListView } from "./LibraryMediaListView";

const SAMPLE_MUSIC_COVER = `data:image/svg+xml;utf8,${encodeURIComponent(
  '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 80 80"><rect width="80" height="80" fill="#ec4899"/><circle cx="40" cy="40" r="18" fill="none" stroke="#fff" stroke-width="5"/></svg>',
)}`;

const SAMPLE_PODCAST_COVER = `data:image/svg+xml;utf8,${encodeURIComponent(
  '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 80 80"><rect width="80" height="80" fill="#0f766e"/><rect x="30" y="18" width="20" height="30" rx="10" fill="#fff"/></svg>',
)}`;

const SAMPLE_ITEMS: readonly LibraryMediaItem[] = [
  {
    id: "m1",
    title: "Nocturne in Neon",
    author: "Synth Archive",
    sourceUrl: "https://youtu.be/m1",
    sourceProvider: "youtube",
    durationSeconds: 235,
    category: "music",
    isCategoryManual: false,
    audioFormat: "mp3",
    bitrateKbps: 320,
    filePath: "C:/Argy/Audio/nocturne.mp3",
    coverArtPath: SAMPLE_MUSIC_COVER,
    lastPositionSeconds: 0,
    createdAtEpochMs: 1_700_000_000_000,
  },
  {
    id: "p1",
    title: "Arquitetura Local-First com SQLite",
    author: "Engenharia Podcast",
    sourceUrl: "https://drive.google.com/file/d/p1/view",
    sourceProvider: "google-drive",
    durationSeconds: 1940,
    category: "podcast",
    isCategoryManual: false,
    audioFormat: "opus",
    bitrateKbps: 160,
    filePath: "C:/Argy/Audio/local-first.opus",
    coverArtPath: SAMPLE_PODCAST_COVER,
    lastPositionSeconds: 420,
    createdAtEpochMs: 1_700_000_010_000,
  },
  {
    id: "m2",
    title: "Live Session 25m (Reclassificada)",
    author: "Acoustic Room",
    sourceUrl: "https://youtu.be/m2",
    sourceProvider: "youtube",
    durationSeconds: 1520,
    category: "music",
    isCategoryManual: true,
    audioFormat: "flac",
    bitrateKbps: 320,
    filePath: "C:/Argy/Audio/live-session.flac",
    coverArtPath: null,
    lastPositionSeconds: 0,
    createdAtEpochMs: 1_700_000_020_000,
  },
];

const SAMPLE_PLAYLISTS: readonly PlaylistSummary[] = [
  { id: "pl-1", name: "Foco Noturno", trackCount: 2, createdAtEpochMs: 100 },
];

const meta: Meta<typeof LibraryMediaListView> = {
  title: "Library/LibraryMediaListView",
  component: LibraryMediaListView,
  args: {
    onPlayItem: () => undefined,
    onChangeCategory: () => undefined,
    onDeleteItem: () => undefined,
    onAddToPlaylist: () => undefined,
    onSaveMetadata: () => Promise.resolve(),
  },
};

export default meta;
type Story = StoryObj<typeof LibraryMediaListView>;

export const EmptyState: Story = {
  args: {
    items: [],
  },
};

export const LoadingState: Story = {
  args: {
    items: [],
    isLoading: true,
  },
};

export const PopulatedMixedLibrary: Story = {
  args: {
    items: SAMPLE_ITEMS,
    playlists: SAMPLE_PLAYLISTS,
  },
};

export const EntryOnlyOnThePhone: Story = {
  args: {
    items: SAMPLE_ITEMS.map((item) => ({ ...item, filePath: "", coverArtPath: null })),
    playlists: SAMPLE_PLAYLISTS,
    onEnqueueItem: () => undefined,
  },
};

export const PodcastsOver20Minutes: Story = {
  args: {
    items: SAMPLE_ITEMS,
    lockedCategory: "podcast",
  },
};

export const ErrorState: Story = {
  args: {
    items: [],
    errorMessage: "Banco SQLite ocupado durante a leitura.",
  },
};
