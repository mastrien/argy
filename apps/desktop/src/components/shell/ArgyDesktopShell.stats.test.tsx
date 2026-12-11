import { act, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { InMemoryDesktopLibraryAdapter } from "@/adapters/inMemoryDesktopLibraryAdapter";
import { InMemoryListeningStatsAdapter } from "@/adapters/inMemoryListeningStatsAdapter";
import { buildPickerSampleTrack } from "@/components/library/pickerSampleTracks";
import { buildSampleListeningRecords } from "@/components/stats/sampleListeningRecords";
import { ThemeModeProvider } from "@/components/theme/ThemeModeProvider";
import { ArgyDesktopShell } from "./ArgyDesktopShell";

describe("ArgyDesktopShell listening statistics", () => {
  afterEach(() => vi.useRealTimers());

  it("counts what plays and writes it before showing the statistics", async () => {
    vi.useFakeTimers({ now: new Date(2026, 11, 11, 10) });
    const listeningStatsPort = new InMemoryListeningStatsAdapter();
    const wait = (ms: number) => act(() => vi.advanceTimersByTimeAsync(ms));
    render(
      <ThemeModeProvider>
        <ArgyDesktopShell
          initialSection="music"
          libraryPort={
            new InMemoryDesktopLibraryAdapter({
              initialItems: [buildPickerSampleTrack("m1", "Alfa")],
            })
          }
          listeningStatsPort={listeningStatsPort}
        />
      </ThemeModeProvider>,
    );
    await wait(0);

    fireEvent.click(screen.getByRole("button", { name: "Reproduzir" }));
    for (let second = 0; second < 3; second += 1) {
      await wait(1000);
    }
    // Menos de 15 s: nada foi gravado até a tela pedir.
    expect(await listeningStatsPort.listListening(null)).toHaveLength(0);
    fireEvent.click(screen.getByRole("button", { name: "Estatísticas" }));
    await wait(0);

    const [record] = await listeningStatsPort.listListening(null);
    expect(record?.listenedMs).toBeGreaterThanOrEqual(2000);
    expect(screen.getByText("em 1 dia com reprodução")).toBeInTheDocument();
  });

  it("opens the statistics section from the sidebar", async () => {
    const listeningStatsPort = new InMemoryListeningStatsAdapter(
      buildSampleListeningRecords(new Date()),
    );
    render(
      <ThemeModeProvider>
        <ArgyDesktopShell
          libraryPort={new InMemoryDesktopLibraryAdapter()}
          listeningStatsPort={listeningStatsPort}
        />
      </ThemeModeProvider>,
    );

    fireEvent.click(await screen.findByRole("button", { name: "Estatísticas" }));

    expect(await screen.findByText("3 h 11 min")).toBeInTheDocument();
  });
});
