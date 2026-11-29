import type { Meta, StoryObj } from "@storybook/react";
import { MediaCoverThumbnail } from "./MediaCoverThumbnail";

const SAMPLE_MUSIC_COVER_SVG = `data:image/svg+xml;utf8,${encodeURIComponent(
  '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 80 80"><defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0%" stop-color="#ec4899"/><stop offset="100%" stop-color="#6366f1"/></linearGradient></defs><rect width="80" height="80" fill="url(#g)"/><circle cx="40" cy="40" r="18" fill="none" stroke="#fff" stroke-width="5"/><circle cx="40" cy="40" r="5" fill="#fff"/></svg>',
)}`;

const SAMPLE_PODCAST_COVER_SVG = `data:image/svg+xml;utf8,${encodeURIComponent(
  '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 80 80"><rect width="80" height="80" fill="#0f766e"/><rect x="30" y="18" width="20" height="30" rx="10" fill="#fff"/><path d="M22 40a18 18 0 0 0 36 0" fill="none" stroke="#fff" stroke-width="4"/></svg>',
)}`;

const meta: Meta<typeof MediaCoverThumbnail> = {
  title: "Library/MediaCoverThumbnail",
  component: MediaCoverThumbnail,
};

export default meta;
type Story = StoryObj<typeof MediaCoverThumbnail>;

export const MusicWithCoverArt: Story = {
  args: {
    title: "Nocturne in Neon",
    category: "music",
    coverArtPath: SAMPLE_MUSIC_COVER_SVG,
    size: "md",
  },
};

export const PodcastWithCoverArt: Story = {
  args: {
    title: "Episódio 19 — Sistemas Locais",
    category: "podcast",
    coverArtPath: SAMPLE_PODCAST_COVER_SVG,
    size: "md",
  },
};

export const MusicFallbackWithoutCover: Story = {
  args: {
    title: "Evening Study",
    category: "music",
    coverArtPath: null,
    size: "md",
  },
};

export const BrokenCoverFallsBackToIcon: Story = {
  args: {
    title: "Podcast Sem Imagem Válida",
    category: "podcast",
    coverArtPath: "data:image/png;base64,invalid",
    size: "sm",
  },
};
