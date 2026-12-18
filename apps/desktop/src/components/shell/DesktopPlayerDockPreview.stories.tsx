import type { Meta, StoryObj } from "@storybook/react";
import { DesktopPlayerDockPreview } from "./DesktopPlayerDockPreview";

const SAMPLE_COVER_SVG = `data:image/svg+xml;utf8,${encodeURIComponent(
  '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 80 80"><rect width="80" height="80" fill="#ec4899"/><circle cx="40" cy="40" r="18" fill="none" stroke="#fff" stroke-width="5"/></svg>',
)}`;

const meta: Meta<typeof DesktopPlayerDockPreview> = {
  title: "Shell/DesktopPlayerDockPreview",
  component: DesktopPlayerDockPreview,
  args: {
    onTogglePlay: () => undefined,
    onSeek: () => undefined,
    onChangeVolume: () => undefined,
    onToggleMute: () => undefined,
    onPrevious: () => undefined,
    onNext: () => undefined,
    onToggleShuffle: () => undefined,
    onChangePlaybackRate: () => undefined,
    onSkipSeconds: () => undefined,
    onToggleQueueDrawer: () => undefined,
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
      mediaId: "m1",
      title: "Analog Drift",
      author: "Night Synth",
      category: "music",
      coverArtPath: SAMPLE_COVER_SVG,
      currentSeconds: 82,
      durationSeconds: 215,
      isPlaying: true,
      shuffleEnabled: true,
      canPrevious: false,
      canNext: true,
      queueCount: 5,
      activePlaylistName: "Foco Noturno",
    },
  },
};

export const MusicNormalPaused: Story = {
  args: {
    track: {
      mediaId: "m2",
      title: "Evening Study",
      author: "Lo-Fi Collective",
      category: "music",
      currentSeconds: 45,
      durationSeconds: 180,
      isPlaying: false,
      shuffleEnabled: false,
      canPrevious: true,
      canNext: true,
      queueCount: 3,
    },
  },
};

export const PodcastPlayingWithSpeed: Story = {
  args: {
    volume: 0.75,
    track: {
      mediaId: "p1",
      title: "Episódio 19 — Sistemas Locais",
      author: "Argy Cast",
      category: "podcast",
      currentSeconds: 1410,
      durationSeconds: 2950,
      isPlaying: true,
      playbackRate: 1.5,
      canPrevious: false,
      canNext: false,
      queueCount: 1,
    },
  },
};

export const MusicMuted: Story = {
  args: {
    volume: 0.6,
    isMuted: true,
    track: {
      mediaId: "m3",
      title: "Silent Session",
      author: "Night Synth",
      category: "music",
      coverArtPath: SAMPLE_COVER_SVG,
      currentSeconds: 50,
      durationSeconds: 210,
      isPlaying: true,
      shuffleEnabled: false,
      canPrevious: true,
      canNext: true,
      queueCount: 2,
    },
  },
};
