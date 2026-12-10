import { act, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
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
    // O resumo atualizado traz as duas capas para o mosaico.
    const [summary] = await port.listMusicPlaylists();
    expect(summary?.previewCovers).toHaveLength(2);
    for (const mosaic of screen.getAllByTestId("playlist-cover-mosaic")) {
      expect(mosaic.children).toHaveLength(4);
    }
  });

  it("queues a playlist track right after the current one, or at the end", async () => {
    const port = new InMemoryDesktopLibraryAdapter({
      initialItems: ["Alfa", "Beta", "Gama"].map((title, index) =>
        buildPickerSampleTrack(`m${index}`, title),
      ),
    });
    const playlist = await port.createMusicPlaylist("Treino");
    await port.addItemsToMusicPlaylist(playlist.id, ["m0", "m1", "m2"]);
    render(
      <ThemeModeProvider>
        <ArgyDesktopShell initialSection="playlists" libraryPort={port} />
      </ThemeModeProvider>,
    );
    // Selecionar a playlist carrega as faixas depois do clique: o act espera.
    const click = async (name: string) => {
      const button = await screen.findByRole("button", { name });
      await act(async () => {
        fireEvent.click(button);
      });
    };

    await click("Treino 3");
    await click("Adicionar Alfa à fila");
    await click("Adicionar Beta à fila");
    await click("Adicionar Gama à fila");
    await click("Abrir fila de reprodução");

    const queue = await screen.findByRole("region", { name: "Fila de reprodução" });
    const queuedOrder = () =>
      within(queue)
        .getAllByRole("button", { name: /^Remover .* da fila$/ })
        .map((button) => button.getAttribute("aria-label")!.split(" ")[1]);
    expect(queuedOrder()).toEqual(["Alfa", "Beta", "Gama"]);

    await click("Tocar Gama em seguida");

    expect(queuedOrder()).toEqual(["Alfa", "Gama", "Beta"]);
  });
});
