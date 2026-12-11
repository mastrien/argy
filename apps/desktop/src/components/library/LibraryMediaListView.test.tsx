import { fireEvent, render, screen, waitFor } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import type { LibraryMediaItem } from "@/domain/mediaCategorization";
import { LibraryMediaListView } from "./LibraryMediaListView";

const ITEMS: readonly LibraryMediaItem[] = [
  {
    id: "m1",
    title: "Solaris Beat",
    author: "Lo-Fi Lab",
    sourceUrl: "https://youtu.be/m1",
    sourceProvider: "youtube",
    durationSeconds: 190,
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
    id: "p1",
    title: "Rust no Desktop",
    author: "Systems Cast",
    sourceUrl: "https://drive.google.com/file/d/p1/view",
    sourceProvider: "google-drive",
    durationSeconds: 1820,
    category: "podcast",
    isCategoryManual: false,
    audioFormat: "flac",
    bitrateKbps: 320,
    filePath: "C:/Argy/p1.flac",
    coverArtPath: null,
    lastPositionSeconds: 0,
    createdAtEpochMs: 200,
  },
];

describe("LibraryMediaListView", () => {
  it("filters by search query and triggers play, category change, and delete", () => {
    const onPlayItem = vi.fn();
    const onChangeCategory = vi.fn();
    const onDeleteItem = vi.fn();

    render(
      <LibraryMediaListView
        items={ITEMS}
        onChangeCategory={onChangeCategory}
        onDeleteItem={onDeleteItem}
        onPlayItem={onPlayItem}
      />,
    );

    fireEvent.change(screen.getByLabelText("Buscar na biblioteca"), {
      target: { value: "Rust" },
    });
    expect(screen.queryByText("Solaris Beat")).not.toBeInTheDocument();
    expect(screen.getByText("Rust no Desktop")).toBeInTheDocument();

    fireEvent.click(screen.getByRole("button", { name: "Reproduzir" }));
    expect(onPlayItem).toHaveBeenCalledWith(ITEMS[1]);

    fireEvent.click(screen.getByRole("button", { name: "Mover para Música" }));
    expect(onChangeCategory).toHaveBeenCalledWith("p1", "music");

    fireEvent.click(
      screen.getByRole("button", { name: "Remover Rust no Desktop" }),
    );
    expect(onDeleteItem).toHaveBeenCalledWith("p1");
  });

  it("opens the editor and forwards the new metadata", async () => {
    const onSaveMetadata = vi.fn(() => Promise.resolve());
    render(
      <LibraryMediaListView
        items={ITEMS}
        onChangeCategory={vi.fn()}
        onDeleteItem={vi.fn()}
        onPlayItem={vi.fn()}
        onSaveMetadata={onSaveMetadata}
      />,
    );

    fireEvent.click(screen.getByRole("button", { name: "Editar Solaris Beat" }));
    fireEvent.change(screen.getByLabelText("Título"), { target: { value: "Solaris II" } });
    fireEvent.click(screen.getByRole("button", { name: "Salvar" }));

    expect(onSaveMetadata).toHaveBeenCalledWith("m1", {
      title: "Solaris II",
      author: "Lo-Fi Lab",
      playbackStartSeconds: 0,
      playbackEndSeconds: null,
    });
    await waitFor(() => expect(screen.queryByRole("dialog")).not.toBeInTheDocument());
  });
});
