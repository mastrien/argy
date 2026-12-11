import { fireEvent, render, screen } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { InMemoryDesktopLibraryAdapter } from "@/adapters/inMemoryDesktopLibraryAdapter";
import { InMemoryListeningStatsAdapter } from "@/adapters/inMemoryListeningStatsAdapter";
import { buildSampleListeningRecords } from "@/components/stats/sampleListeningRecords";
import { ThemeModeProvider } from "@/components/theme/ThemeModeProvider";
import { ArgyDesktopShell } from "./ArgyDesktopShell";

describe("ArgyDesktopShell listening statistics", () => {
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
