import type { Meta, StoryObj } from "@storybook/react";
import type { PlaylistCoverTile } from "@/domain/mediaCategorization";
import { PlaylistCoverMosaic } from "./PlaylistCoverMosaic";

const square = (color: string): PlaylistCoverTile => ({
  coverArtPath: `data:image/svg+xml,<svg xmlns="http://www.w3.org/2000/svg" width="8" height="8"><rect width="8" height="8" fill="${color}"/></svg>`,
  category: "music",
});

const meta: Meta<typeof PlaylistCoverMosaic> = {
  title: "Library/PlaylistCoverMosaic",
  component: PlaylistCoverMosaic,
};

export default meta;
type Story = StoryObj<typeof PlaylistCoverMosaic>;

export const EmptyPlaylist: Story = { args: { covers: [] } };

export const SingleCover: Story = { args: { covers: [square("teal")] } };

export const TwoCovers: Story = { args: { covers: [square("teal"), square("orange")] } };

export const FourCovers: Story = {
  args: { covers: [square("teal"), square("orange"), square("purple"), square("gray")] },
};

export const MissingArt: Story = {
  args: {
    covers: [
      { coverArtPath: null, category: "music" },
      { coverArtPath: null, category: "podcast" },
    ],
  },
};
