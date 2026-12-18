import { act, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { InMemoryAudioDeduplicationAdapter } from "@/adapters/audioDeduplicationAdapters";
import { InMemoryDesktopLibraryAdapter } from "@/adapters/inMemoryDesktopLibraryAdapter";
import { buildPickerSampleTrack } from "@/components/library/pickerSampleTracks";
import { ThemeModeProvider } from "@/components/theme/ThemeModeProvider";
import { ArgyDesktopShell } from "./ArgyDesktopShell";

describe("ArgyDesktopShell deduplication", () => {
  it("removes a duplicate from settings and reloads the library", async () => {
    const libraryPort = new InMemoryDesktopLibraryAdapter({
      initialItems: [buildPickerSampleTrack("a", "Alfa"), buildPickerSampleTrack("b", "Beta")],
    });
    const sourceInfo = { sourceKey: "youtube:same", sizeBytes: 1024 };
    render(
      <ThemeModeProvider>
        <ArgyDesktopShell
          audioDeduplicationPort={
            new InMemoryAudioDeduplicationAdapter(libraryPort, {
              a: sourceInfo,
              b: sourceInfo,
            })
          }
          initialSection="settings"
          libraryPort={libraryPort}
        />
      </ThemeModeProvider>,
    );
    // A verificação é assíncrona: o act espera o que o clique dispara.
    const click = async (name: string) => {
      const button = await screen.findByRole("button", { name });
      await act(async () => {
        fireEvent.click(button);
      });
    };

    await waitFor(() =>
      expect(screen.getByRole("button", { name: "Verificar duplicatas" })).toBeEnabled(),
    );
    await click("Verificar duplicatas");
    await click("Remover duplicatas (1)");
    await click("Confirmar remoção");

    expect(await screen.findByText(/1 cópias removidas/)).toBeInTheDocument();
    await click("Fechar");
    await click("Músicas");
    expect(await screen.findByText("Alfa")).toBeInTheDocument();
    expect(screen.queryByText("Beta")).not.toBeInTheDocument();
  });
});
