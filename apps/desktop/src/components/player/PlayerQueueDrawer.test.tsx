import { fireEvent, render, screen } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import type { LibraryMediaItem } from "@/domain/mediaCategorization";
import { PlayerQueueDrawer } from "./PlayerQueueDrawer";

const SAMPLE_TRACKS: readonly LibraryMediaItem[] = [
  {
    id: "m1",
    title: "Faixa Um",
    author: "Artista A",
    sourceUrl: "https://youtu.be/m1",
    sourceProvider: "youtube",
    durationSeconds: 200,
    category: "music",
    isCategoryManual: false,
    audioFormat: "mp3",
    bitrateKbps: 320,
    filePath: "C:/Argy/m1.mp3",
    coverArtPath: null,
    lastPositionSeconds: 0,
    createdAtEpochMs: 100,
  },
  {
    id: "m2",
    title: "Faixa Dois",
    author: "Artista B",
    sourceUrl: "https://youtu.be/m2",
    sourceProvider: "youtube",
    durationSeconds: 240,
    category: "music",
    isCategoryManual: false,
    audioFormat: "flac",
    bitrateKbps: 320,
    filePath: "C:/Argy/m2.flac",
    coverArtPath: null,
    lastPositionSeconds: 0,
    createdAtEpochMs: 200,
  },
];

describe("PlayerQueueDrawer", () => {
  it("renders empty state when queue has no tracks and hides when closed", () => {
    const { rerender } = render(
      <PlayerQueueDrawer
        isOpen={false}
        onClose={vi.fn()}
        onRemoveTrack={vi.fn()}
        onSelectTrack={vi.fn()}
        tracks={SAMPLE_TRACKS}
      />,
    );
    expect(screen.queryByLabelText("Fila de reprodução")).not.toBeInTheDocument();

    rerender(
      <PlayerQueueDrawer
        isOpen
        onClose={vi.fn()}
        onRemoveTrack={vi.fn()}
        onSelectTrack={vi.fn()}
        tracks={[]}
      />,
    );
    expect(screen.getByText(/fila de reprodução está vazia/i)).toBeInTheDocument();
  });

  it("triggers select, remove, and shuffle callbacks", () => {
    const onSelectTrack = vi.fn();
    const onRemoveTrack = vi.fn();
    const onToggleShuffle = vi.fn();

    render(
      <PlayerQueueDrawer
        activePlaylistName="Foco Noturno"
        activeTrackId="m1"
        isOpen
        onClose={vi.fn()}
        onRemoveTrack={onRemoveTrack}
        onSelectTrack={onSelectTrack}
        onToggleShuffle={onToggleShuffle}
        shuffleEnabled={false}
        tracks={SAMPLE_TRACKS}
      />,
    );

    expect(screen.getByText("Playlist: Foco Noturno")).toBeInTheDocument();
    expect(screen.getByText("Tocando")).toBeInTheDocument();

    fireEvent.click(screen.getByRole("button", { name: "Tocar Faixa Dois agora" }));
    expect(onSelectTrack).toHaveBeenCalledWith(SAMPLE_TRACKS[1]);

    fireEvent.click(screen.getByRole("button", { name: "Remover Faixa Dois da fila" }));
    expect(onRemoveTrack).toHaveBeenCalledWith("m2");

    fireEvent.click(screen.getByRole("button", { name: "Aleatório" }));
    expect(onToggleShuffle).toHaveBeenCalledTimes(1);
  });
});
