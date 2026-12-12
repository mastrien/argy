import { act, fireEvent, render, screen } from "@testing-library/react";
import { describe, expect, it } from "vitest";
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
    expect(screen.getByText(/1 faixas em /)).toBeInTheDocument();
  });
});
