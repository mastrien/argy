import { fireEvent, render, screen } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import type { LibraryMediaItem, PlaylistSummary } from "@/domain/mediaCategorization";
import { PlaylistsManagerView } from "./PlaylistsManagerView";

const PLAYLISTS: readonly PlaylistSummary[] = [
  { id: "pl-1", name: "Favoritas", trackCount: 1, createdAtEpochMs: 100 },
];

const TRACKS: readonly LibraryMediaItem[] = [
  {
    id: "m1",
    title: "Faixa Alfa",
    author: "Banda Beta",
    sourceUrl: "https://youtu.be/m1",
    sourceProvider: "youtube",
    durationSeconds: 180,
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

describe("PlaylistsManagerView", () => {
  it("disables creation when blank and forwards create/remove actions", () => {
    const onCreatePlaylist = vi.fn();
    const onRemoveTrack = vi.fn();

    render(
      <PlaylistsManagerView
        onCreatePlaylist={onCreatePlaylist}
        onDeletePlaylist={vi.fn()}
        onPlayTrack={vi.fn()}
        onRemoveTrack={onRemoveTrack}
        onSelectPlaylist={vi.fn()}
        playlists={PLAYLISTS}
        selectedPlaylistId="pl-1"
        selectedTracks={TRACKS}
      />,
    );

    const createBtn = screen.getByRole("button", { name: "Criar playlist" });
    expect(createBtn).toBeDisabled();

    fireEvent.change(screen.getByLabelText("Nome da nova playlist"), {
      target: { value: "  Treino  " },
    });
    expect(createBtn).toBeEnabled();
    fireEvent.click(createBtn);
    expect(onCreatePlaylist).toHaveBeenCalledWith("Treino");

    fireEvent.click(
      screen.getByRole("button", { name: "Remover Faixa Alfa da playlist" }),
    );
    expect(onRemoveTrack).toHaveBeenCalledWith("pl-1", "m1");
  });
});
