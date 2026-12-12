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
