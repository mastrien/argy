import { act, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { InMemoryDesktopLibraryAdapter } from "@/adapters/inMemoryDesktopLibraryAdapter";
import { ThemeModeProvider } from "@/components/theme/ThemeModeProvider";
import {
  PLAYER_MUTED_STORAGE_KEY,
  PLAYER_VOLUME_STORAGE_KEY,
} from "@/domain/playerVolume";
import { ArgyDesktopShell } from "./ArgyDesktopShell";

describe("ArgyDesktopShell volume control", () => {
  beforeEach(() => {
    window.localStorage.clear();
    vi.spyOn(window.HTMLMediaElement.prototype, "pause").mockImplementation(
      () => undefined,
    );
  });

  afterEach(() => {
    vi.restoreAllMocks();
  });

  it("controls the audio element volume and persists across remounts", async () => {
    const port = new InMemoryDesktopLibraryAdapter();
    const previewTrack = {
      mediaId: "m1",
      title: "Faixa Teste",
      author: "Autor",
      category: "music" as const,
      playableSrc: "asset://song.mp3",
      currentSeconds: 10,
      durationSeconds: 180,
      isPlaying: false,
    };

    const first = await act(async () =>
      render(
        <ThemeModeProvider>
          <ArgyDesktopShell libraryPort={port} previewTrack={previewTrack} />
        </ThemeModeProvider>,
      ),
    );

    const slider = screen.getByRole("slider", { name: "Volume" });
    const audio = first.container.querySelector("audio")!;
    expect(slider).toHaveValue("100");
    expect(audio.volume).toBe(1);
    expect(audio.muted).toBe(false);

    fireEvent.change(slider, { target: { value: "35" } });
    expect(slider).toHaveValue("35");
    expect(audio.volume).toBe(0.35);
    expect(audio.muted).toBe(false);
    expect(window.localStorage.getItem(PLAYER_VOLUME_STORAGE_KEY)).toBe("0.35");

    fireEvent.click(screen.getByRole("button", { name: "Silenciar" }));
    expect(slider).toHaveValue("0");
    expect(audio.volume).toBe(0);
    expect(audio.muted).toBe(true);
    expect(window.localStorage.getItem(PLAYER_MUTED_STORAGE_KEY)).toBe("true");
    first.unmount();

    const second = await act(async () =>
      render(
        <ThemeModeProvider>
          <ArgyDesktopShell libraryPort={port} previewTrack={previewTrack} />
        </ThemeModeProvider>,
      ),
    );

    const restoredSlider = screen.getByRole("slider", { name: "Volume" });
    const restoredAudio = second.container.querySelector("audio")!;
    expect(restoredSlider).toHaveValue("0");
    expect(restoredAudio.volume).toBe(0);
    expect(restoredAudio.muted).toBe(true);

    fireEvent.click(screen.getByRole("button", { name: "Ativar som" }));
    expect(restoredSlider).toHaveValue("35");
    expect(restoredAudio.volume).toBe(0.35);
    expect(restoredAudio.muted).toBe(false);
  });
});
