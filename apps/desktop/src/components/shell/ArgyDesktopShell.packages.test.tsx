import { act, fireEvent, render, screen } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import { InMemoryDesktopLibraryAdapter } from "@/adapters/inMemoryDesktopLibraryAdapter";
import { InMemoryMusicPackageAdapter } from "@/adapters/musicPackageAdapters";
import { buildPickerSampleTrack } from "@/components/library/pickerSampleTracks";
import { ThemeModeProvider } from "@/components/theme/ThemeModeProvider";
import { ArgyDesktopShell } from "./ArgyDesktopShell";

describe("ArgyDesktopShell music packages", () => {
  it("exports the library from settings", async () => {
    const musicPackagePort = new InMemoryMusicPackageAdapter();
    render(
      <ThemeModeProvider>
        <ArgyDesktopShell
          initialSection="settings"
          libraryPort={
            new InMemoryDesktopLibraryAdapter({
              initialItems: [buildPickerSampleTrack("a", "Alfa")],
            })
          }
          musicPackagePort={musicPackagePort}
        />
      </ThemeModeProvider>,
    );
    await act(async () => {});
    const click = (name: string) =>
      act(async () => {
        fireEvent.click(screen.getByRole("button", { name }));
      });

    await click("Exportar faixas");
    await click("Exportar (1)");

    expect(musicPackagePort.exportedIds).toEqual(["a"]);
    expect(screen.getByText(/1 faixa em /)).toBeInTheDocument();
  });

  it("keeps an import running while the user visits another section", async () => {
    const musicPackagePort = new InMemoryMusicPackageAdapter([
      {
        id: "t1",
        title: "Nova",
        author: "A",
        durationSeconds: 1,
        audioBytes: 1,
        alreadyInLibrary: false,
      },
    ]);
    let release: () => void = () => undefined;
    vi.spyOn(musicPackagePort, "importTrack").mockImplementationOnce(
      () =>
        new Promise((resolve) => {
          release = () => resolve({ status: "imported", mediaId: "m9" });
        }),
    );
    render(
      <ThemeModeProvider>
        <ArgyDesktopShell initialSection="settings" musicPackagePort={musicPackagePort} />
      </ThemeModeProvider>,
    );
    await act(async () => {});
    const click = (name: string) =>
      act(async () => {
        fireEvent.click(screen.getByRole("button", { name }));
      });

    await click("Importar pacote");
    await click("Importar (1)");
    await click("Músicas");
    await act(async () => release());
    await click("Configurações");

    expect(screen.getByText("1 faixa importada.")).toBeInTheDocument();
    expect(musicPackagePort.discardedIds).toEqual([]);
  });
});
