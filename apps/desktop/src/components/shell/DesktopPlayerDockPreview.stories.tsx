import type { Meta, StoryObj } from "@storybook/react";
import { DesktopPlayerDockPreview } from "./DesktopPlayerDockPreview";

const meta: Meta<typeof DesktopPlayerDockPreview> = {
  title: "Shell/DesktopPlayerDockPreview",
  component: DesktopPlayerDockPreview,
  args: {
    onTogglePlay: () => undefined,
    onSeek: () => undefined,
  },
};

export default meta;
type Story = StoryObj<typeof DesktopPlayerDockPreview>;

export const EmptyNoTrack: Story = {
  args: {
    track: undefined,
  },
};

export const MusicShuffleActive: Story = {
  args: {
    track: {
      title: "Analog Drift",
      author: "Night Synth",
      category: "music",
      currentSeconds: 82,
      durationSeconds: 215,
      isPlaying: true,
      shuffleEnabled: true,
    },
  },
};

export const MusicNormalPaused: Story = {
  args: {
    track: {
      title: "Evening Study",
      author: "Lo-Fi Collective",
      category: "music",
      currentSeconds: 45,
      durationSeconds: 180,
      isPlaying: false,
      shuffleEnabled: false,
    },
  },
};

export const PodcastPlayingWithSpeed: Story = {
  args: {
    track: {
      title: "Episódio 19 — Sistemas Locais",
      author: "Argy Cast",
      category: "podcast",
      currentSeconds: 1410,
      durationSeconds: 2950,
      isPlaying: true,
      playbackRate: 1.5,
    },
  },
};
