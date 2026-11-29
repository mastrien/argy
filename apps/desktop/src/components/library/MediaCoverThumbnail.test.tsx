import { fireEvent, render, screen } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { MediaCoverThumbnail } from "./MediaCoverThumbnail";

describe("MediaCoverThumbnail", () => {
  it("renders cover image for data URLs and falls back to icon on error", () => {
    render(
      <MediaCoverThumbnail
        category="music"
        coverArtPath="data:image/png;base64,iVBORw0KGgo="
        title="Faixa Com Capa"
      />,
    );

    const img = screen.getByRole("img", { name: "Capa de Faixa Com Capa" });
    expect(img).toHaveAttribute("src", "data:image/png;base64,iVBORw0KGgo=");

    fireEvent.error(img);
    expect(
      screen.queryByRole("img", { name: "Capa de Faixa Com Capa" }),
    ).not.toBeInTheDocument();
  });

  it("renders fallback icon without img when coverArtPath is null", () => {
    render(
      <MediaCoverThumbnail
        category="podcast"
        coverArtPath={null}
        title="Podcast Sem Capa"
      />,
    );

    expect(
      screen.queryByRole("img", { name: "Capa de Podcast Sem Capa" }),
    ).not.toBeInTheDocument();
  });
});
