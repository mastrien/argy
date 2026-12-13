import { act, fireEvent, render, screen } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { InMemoryDesktopLibraryAdapter } from "@/adapters/inMemoryDesktopLibraryAdapter";
import { InMemorySyncAdapter } from "@/adapters/syncAdapters";
import { buildPickerSampleTrack } from "@/components/library/pickerSampleTracks";
import { SYNC_PAIRING } from "@/components/sync/sampleSyncStatus";
import { ThemeModeProvider } from "@/components/theme/ThemeModeProvider";
import { ArgyDesktopShell } from "./ArgyDesktopShell";

describe("ArgyDesktopShell phone sync", () => {
  it("reloads the library when the phone changes it", async () => {
    const libraryPort = new InMemoryDesktopLibraryAdapter({
      initialItems: [buildPickerSampleTrack("m1", "Alfa")],
    });
    const syncPort = new InMemorySyncAdapter();
    await act(async () => {
      render(
        <ThemeModeProvider>
          <ArgyDesktopShell
            initialSection="music"
            libraryPort={libraryPort}
            syncPort={syncPort}
          />
        </ThemeModeProvider>,
      );
    });
    expect(screen.getByText("Alfa")).toBeInTheDocument();

    await act(async () => {
      await libraryPort.deleteLibraryItem("m1");
    });
    await act(async () => syncPort.emitLibraryChanged());

    expect(screen.queryByText("Alfa")).not.toBeInTheDocument();
  });

  it("offers to ask the phone when a track without audio is played", async () => {
    const remote = { ...buildPickerSampleTrack("m2", "Longe"), filePath: "" };
    const syncPort = new InMemorySyncAdapter();
    syncPort.peerOverview = {
      onlyOnPhone: [{ id: "m2", title: "Longe", author: remote.author }],
      onlyOnComputer: [],
      requests: [],
    };
    await act(async () => {
      render(
        <ThemeModeProvider>
          <ArgyDesktopShell
            initialSection="music"
            libraryPort={new InMemoryDesktopLibraryAdapter({ initialItems: [remote] })}
            syncPort={syncPort}
          />
        </ThemeModeProvider>,
      );
    });
    const click = async (name: string) => {
      await act(async () => {
        fireEvent.click(screen.getByRole("button", { name }));
      });
    };

    await click("Reproduzir");
    await click("Pedir ao celular");

    expect(syncPort.peerOverview.requests.map((request) => request.id)).toEqual(["m2"]);
    expect(screen.getByRole("alertdialog")).toHaveTextContent("Pedido feito");
  });

  it("offers the same from inside a playlist", async () => {
    const remote = { ...buildPickerSampleTrack("m2", "Longe"), filePath: "" };
    const libraryPort = new InMemoryDesktopLibraryAdapter({ initialItems: [remote] });
    const playlist = await libraryPort.createMusicPlaylist("Viagem");
    await libraryPort.addItemToMusicPlaylist(playlist.id, "m2");
    const syncPort = new InMemorySyncAdapter();
    syncPort.peerOverview = {
      onlyOnPhone: [{ id: "m2", title: "Longe", author: remote.author }],
      onlyOnComputer: [],
      requests: [],
    };
    render(
      <ThemeModeProvider>
        <ArgyDesktopShell initialSection="playlists" libraryPort={libraryPort} syncPort={syncPort} />
      </ThemeModeProvider>,
    );
    const click = async (name: string) => {
      const target = await screen.findByRole("button", { name });
      await act(async () => {
        fireEvent.click(target);
      });
    };

    await click("Viagem 1");
    await click("Tocar Longe");
    await click("Pedir ao celular");

    expect(syncPort.peerOverview.requests.map((request) => request.id)).toEqual(["m2"]);
  });

  it("shows the pairing code inside the settings", async () => {
    await act(async () => {
      render(
        <ThemeModeProvider>
          <ArgyDesktopShell
            initialSection="music"
            libraryPort={new InMemoryDesktopLibraryAdapter()}
            syncPort={new InMemorySyncAdapter(SYNC_PAIRING)}
          />
        </ThemeModeProvider>,
      );
    });
    expect(screen.queryByText("Sincronizar com o celular")).not.toBeInTheDocument();

    await act(async () => {
      fireEvent.click(screen.getByRole("button", { name: "Configurações" }));
    });

    expect(
      screen.getByRole("img", { name: "Código QR para parear o celular" }),
    ).toBeInTheDocument();
  });
});
