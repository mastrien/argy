import type { Meta, StoryObj } from "@storybook/react";
import type { LibraryMediaItem, PlaylistSummary } from "@/domain/mediaCategorization";
import { PlaylistsManagerView } from "./PlaylistsManagerView";

const SAMPLE_PLAYLISTS: readonly PlaylistSummary[] = [
  {
    id: "pl-1",
    name: "Foco Noturno",
    trackCount: 2,
    createdAtEpochMs: 100,
    previewCovers: [
      { coverArtPath: null, category: "music" },
      { coverArtPath: null, category: "podcast" },
    ],
  },
  { id: "pl-2", name: "Corrida", trackCount: 0, createdAtEpochMs: 90 },
];

const SAMPLE_TRACKS: readonly LibraryMediaItem[] = [
  {
    id: "m1",
    title: "Ambient Wave",
    author: "Studio North",
    sourceUrl: "https://youtu.be/m1",
    sourceProvider: "youtube",
    durationSeconds: 215,
    category: "music",
    isCategoryManual: false,
    audioFormat: "mp3",
    bitrateKbps: 320,
    filePath: "C:/Argy/m1.mp3",
    coverArtPath: null,
    lastPositionSeconds: 0,
    createdAtEpochMs: 100,
  },
];

const meta: Meta<typeof PlaylistsManagerView> = {
  title: "Library/PlaylistsManagerView",
  component: PlaylistsManagerView,
  args: {
    onSelectPlaylist: () => undefined,
    onCreatePlaylist: () => undefined,
    onDeletePlaylist: () => undefined,
    onRemoveTrack: () => undefined,
    onPlayTrack: () => undefined,
    libraryItems: SAMPLE_TRACKS,
    onAddTracks: () => Promise.resolve(),
    onEnqueueTrack: () => undefined,
  },
};

export default meta;
type Story = StoryObj<typeof PlaylistsManagerView>;

export const EmptyPlaylists: Story = {
  args: {
    playlists: [],
    selectedPlaylistId: null,
    selectedTracks: [],
  },
};

export const PopulatedPlaylistWithTracks: Story = {
  args: {
    playlists: SAMPLE_PLAYLISTS,
    selectedPlaylistId: "pl-1",
    selectedTracks: SAMPLE_TRACKS,
  },
};

export const PlaylistOnlyOnThePhone: Story = {
  args: {
    playlists: SAMPLE_PLAYLISTS,
    selectedPlaylistId: "pl-1",
    selectedTracks: SAMPLE_TRACKS.map((track) => ({ ...track, filePath: "" })),
    onPlayPlaylist: () => undefined,
  },
};

export const ErrorState: Story = {
  args: {
    playlists: SAMPLE_PLAYLISTS,
    selectedPlaylistId: "pl-1",
    selectedTracks: [],
    errorMessage: "Não foi possível atualizar a playlist no SQLite.",
  },
};
