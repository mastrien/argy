import { fireEvent, render, screen, waitFor } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { InMemoryDesktopLibraryAdapter } from "@/adapters/inMemoryDesktopLibraryAdapter";
import { buildPickerSampleTrack } from "@/components/library/pickerSampleTracks";
import { ThemeModeProvider } from "@/components/theme/ThemeModeProvider";
import { ArgyDesktopShell } from "./ArgyDesktopShell";

describe("ArgyDesktopShell bulk playlist add", () => {
  it("adds the picked tracks and refreshes the open playlist", async () => {
    const port = new InMemoryDesktopLibraryAdapter({
      initialItems: [buildPickerSampleTrack("m1", "Alfa"), buildPickerSampleTrack("m2", "Beta")],
    });
    const playlist = await port.createMusicPlaylist("Treino");
    await port.addItemToMusicPlaylist(playlist.id, "m1");
    render(
      <ThemeModeProvider>
        <ArgyDesktopShell initialSection="playlists" libraryPort={port} />
      </ThemeModeProvider>,
    );

    fireEvent.click(await screen.findByRole("button", { name: /^Treino/ }));
    fireEvent.click(await screen.findByRole("button", { name: "Adicionar músicas" }));
    expect(screen.getByRole("checkbox", { name: /Alfa/ })).toBeDisabled();
    fireEvent.click(screen.getByRole("button", { name: "Selecionar visíveis" }));
    fireEvent.click(screen.getByRole("button", { name: "Adicionar (1)" }));

    await waitFor(() => expect(screen.queryByRole("dialog")).not.toBeInTheDocument());
    expect(await screen.findByRole("button", { name: "Tocar Beta" })).toBeInTheDocument();
    await expect(port.listMusicPlaylistItems(playlist.id)).resolves.toHaveLength(2);
  });
});
