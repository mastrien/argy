import { render, screen } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { LibraryMediaListView } from "./LibraryMediaListView";
import { PlaylistsManagerView } from "./PlaylistsManagerView";
import { buildPickerSampleTrack } from "./pickerSampleTracks";

const local = buildPickerSampleTrack("a", "Aqui");
const remote = { ...buildPickerSampleTrack("b", "Longe"), filePath: "" };
const ignore = () => undefined;
const button = (name: string) => screen.getByRole("button", { name });

describe("entries without audio", () => {
  it("are labelled and cannot be played or queued from the library", () => {
    render(
      <LibraryMediaListView
        items={[remote]}
        onAddToPlaylist={ignore}
        onChangeCategory={ignore}
        onDeleteItem={ignore}
        onEnqueueItem={ignore}
        onPlayItem={ignore}
        onSaveMetadata={() => Promise.resolve()}
        playlists={[]}
      />,
    );

    expect(screen.getByText("Só no celular")).toBeInTheDocument();
    expect(button("Reproduzir")).toBeDisabled();
    expect(button("Adicionar Longe à fila")).toBeDisabled();
    expect(button("Remover Longe")).toBeEnabled();
  });

  it("cannot be played from a playlist, which still plays what it has", () => {
    const renderPlaylist = (tracks: (typeof local)[]) =>
      render(
        <PlaylistsManagerView
          libraryItems={tracks}
          onAddTracks={() => Promise.resolve()}
          onCreatePlaylist={ignore}
          onDeletePlaylist={ignore}
          onEnqueueTrack={ignore}
          onPlayPlaylist={ignore}
          onPlayTrack={ignore}
          onRemoveTrack={ignore}
          onSelectPlaylist={ignore}
          playlists={[{ id: "p", name: "Viagem", trackCount: tracks.length, createdAtEpochMs: 1 }]}
          selectedPlaylistId="p"
          selectedTracks={tracks}
        />,
      );
    const playAll = () => screen.getByRole("button", { name: /Reproduzir|Tocar playlist/ });

    const first = renderPlaylist([remote]);
    expect(button("Tocar Longe")).toBeDisabled();
    expect(button("Tocar Longe em seguida")).toBeDisabled();
    expect(button("Adicionar Longe à fila")).toBeDisabled();
    expect(screen.getByText(/Só no celular/)).toBeInTheDocument();
    expect(playAll()).toBeDisabled();
    first.unmount();

    renderPlaylist([remote, local]);
    expect(playAll()).toBeEnabled();
    expect(button("Tocar Aqui")).toBeEnabled();
  });
});
