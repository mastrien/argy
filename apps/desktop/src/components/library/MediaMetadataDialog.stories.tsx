import type { Meta, StoryObj } from "@storybook/react";
import { MediaMetadataDialog } from "./MediaMetadataDialog";

const meta: Meta<typeof MediaMetadataDialog> = {
  title: "Library/MediaMetadataDialog",
  component: MediaMetadataDialog,
  // O transform contém o overlay fixed: cada tema mostra o próprio diálogo.
  decorators: [
    (Story) => (
      <div className="relative h-96 transform-gpu">
        <Story />
      </div>
    ),
  ],
  args: {
    item: {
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
    onClose: () => undefined,
    onSave: () => Promise.resolve(),
  },
};

export default meta;
type Story = StoryObj<typeof MediaMetadataDialog>;

export const Editing: Story = {};

export const WithPlaybackWindow: Story = {
  args: {
    item: {
      id: "m2",
      title: "Faixa com corte",
      author: "Studio North",
      sourceUrl: "https://youtu.be/m2",
      sourceProvider: "youtube",
      durationSeconds: 215,
      category: "music",
      isCategoryManual: false,
      audioFormat: "mp3",
      bitrateKbps: 320,
      filePath: "C:/Argy/m2.mp3",
      coverArtPath: null,
      lastPositionSeconds: 0,
      playbackStartSeconds: 12,
      playbackEndSeconds: 190,
      createdAtEpochMs: 100,
    },
  },
};

export const Saving: Story = { args: { initialSaving: true } };

export const SaveError: Story = {
  args: { initialError: "O arquivo de áudio não está mais em C:/Argy/m1.mp3." },
};
