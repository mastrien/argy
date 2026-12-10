import { fireEvent, render, screen } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import type { PlaylistCoverTile } from "@/domain/mediaCategorization";
import { PlaylistCoverMosaic } from "./PlaylistCoverMosaic";

const tile = (name: string): PlaylistCoverTile => ({
  coverArtPath: `data:image/png;base64,${name}`,
  category: "music",
});

const mosaic = () => screen.getByTestId("playlist-cover-mosaic");
const images = () => mosaic().querySelectorAll("img");

describe("PlaylistCoverMosaic", () => {
  it.each([
    [0, 0, 1],
    [1, 1, 1],
    [2, 2, 4],
    [4, 4, 4],
    [6, 4, 4],
  ])("renders %i tracks as %i images in %i cells", (tracks, imageCount, cells) => {
    render(
      <PlaylistCoverMosaic
        covers={Array.from({ length: tracks }, (_, index) => tile(`t${index}`))}
      />,
    );

    expect(images()).toHaveLength(imageCount);
    expect(mosaic().children).toHaveLength(cells);
  });

  it("falls back to an icon when an image cannot load", () => {
    render(<PlaylistCoverMosaic covers={[tile("broken")]} />);

    fireEvent.error(images()[0]!);

    expect(images()).toHaveLength(0);
    expect(mosaic().querySelector("svg")).not.toBeNull();
  });
});
