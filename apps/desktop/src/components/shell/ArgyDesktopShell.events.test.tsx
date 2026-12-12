import { fireEvent, render, screen, waitFor } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { InMemoryDesktopLibraryAdapter } from "@/adapters/inMemoryDesktopLibraryAdapter";
import { InMemoryPlaybackInteractionAdapter } from "@/adapters/playbackInteractionAdapters";
import { buildPickerSampleTrack } from "@/components/library/pickerSampleTracks";
import { ThemeModeProvider } from "@/components/theme/ThemeModeProvider";
import { ArgyDesktopShell } from "./ArgyDesktopShell";

describe("ArgyDesktopShell playback events", () => {
  it("sends what the player does to the interaction port", async () => {
    const playbackInteractionPort = new InMemoryPlaybackInteractionAdapter();
    render(
      <ThemeModeProvider>
        <ArgyDesktopShell
          initialSection="music"
          libraryPort={
            new InMemoryDesktopLibraryAdapter({
              initialItems: [buildPickerSampleTrack("m1", "Alfa")],
            })
          }
          playbackInteractionPort={playbackInteractionPort}
        />
      </ThemeModeProvider>,
    );

    fireEvent.click(await screen.findByRole("button", { name: "Reproduzir" }));

    await waitFor(() =>
      expect(playbackInteractionPort.events.map((event) => event.eventType)).toEqual([
        "user_started",
      ]),
    );
  });
});
