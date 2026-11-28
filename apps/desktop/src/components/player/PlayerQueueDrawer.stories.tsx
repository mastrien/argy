import type { Meta, StoryObj } from "@storybook/react";
import type { LibraryMediaItem } from "@/domain/mediaCategorization";
import { PlayerQueueDrawer } from "./PlayerQueueDrawer";

const SAMPLE_QUEUE = [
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
    filePath: "C:/Argy/Audio/m1.mp3",
    coverArtPath: null,
    lastPositionSeconds: 0,
    createdAtEpochMs: 100,
  },
  {
    id: "m2",
    title: "Analog Drift",
    author: "Night Synth",
    sourceUrl: "https://youtu.be/m2",
    sourceProvider: "youtube",
    durationSeconds: 215,
    category: "music",
    isCategoryManual: false,
    audioFormat: "flac",
    bitrateKbps: 320,
    filePath: "C:/Argy/Audio/m2.flac",
    coverArtPath: null,
    lastPositionSeconds: 0,
    createdAtEpochMs: 200,
  },
  {
    id: "p1",
    title: "Episódio 19 — Sistemas Locais",
    author: "Argy Cast",
    sourceUrl: "https://drive.google.com/file/d/p1/view",
    sourceProvider: "google-drive",
    durationSeconds: 2950,
    category: "podcast",
    isCategoryManual: false,
    audioFormat: "opus",
    bitrateKbps: 160,
    filePath: "C:/Argy/Audio/p1.opus",
    coverArtPath: null,
    lastPositionSeconds: 640,
    createdAtEpochMs: 300,
  },
] as const satisfies readonly LibraryMediaItem[];

const meta: Meta<typeof PlayerQueueDrawer> = {
  title: "Player/PlayerQueueDrawer",
  component: PlayerQueueDrawer,
  args: {
    isOpen: true,
    onSelectTrack: () => undefined,
    onRemoveTrack: () => undefined,
    onToggleShuffle: () => undefined,
    onClose: () => undefined,
  },
};

export default meta;
type Story = StoryObj<typeof PlayerQueueDrawer>;

export const EmptyQueue: Story = {
  args: {
    tracks: [],
  },
};

export const PlaylistQueueSequential: Story = {
  args: {
    tracks: SAMPLE_QUEUE,
    activeTrackId: "m1",
    activePlaylistName: "Foco Noturno",
    shuffleEnabled: false,
  },
};

export const PlaylistQueueShuffled: Story = {
  args: {
    tracks: [SAMPLE_QUEUE[1], SAMPLE_QUEUE[2], SAMPLE_QUEUE[0]],
    activeTrackId: "m2",
    activePlaylistName: "Foco Noturno",
    shuffleEnabled: true,
  },
};
