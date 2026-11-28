import { fireEvent, render, screen } from "@testing-library/react";
import { beforeEach, describe, expect, it, vi } from "vitest";
import { ThemeModeProvider } from "@/components/theme/ThemeModeProvider";
import { ArgyDesktopShell } from "./ArgyDesktopShell";

describe("ArgyDesktopShell", () => {
  beforeEach(() => {
    window.localStorage.clear();
    document.documentElement.classList.remove("dark");
  });

  it("navigates between sidebar sections and updates active header", () => {
    render(
      <ThemeModeProvider>
        <ArgyDesktopShell initialSection="music" />
      </ThemeModeProvider>,
    );

    expect(screen.getByRole("heading", { name: "Músicas" })).toBeInTheDocument();
    fireEvent.click(screen.getByRole("button", { name: "Podcasts" }));
    expect(
      screen.getByRole("heading", { name: "Podcasts" }),
    ).toBeInTheDocument();
  });

  it("validates URL source and submits only YouTube or Google Drive links", () => {
    const onSubmitUrl = vi.fn();
    render(
      <ThemeModeProvider>
        <ArgyDesktopShell onSubmitUrl={onSubmitUrl} />
      </ThemeModeProvider>,
    );

    const input = screen.getByLabelText("URL do YouTube ou Google Drive");
    const submitBtn = screen.getByRole("button", {
      name: "Adicionar download",
    });

    expect(submitBtn).toBeDisabled();

    fireEvent.change(input, { target: { value: "https://example.com/file" } });
    expect(screen.getByText("Fonte não suportada")).toBeInTheDocument();
    expect(submitBtn).toBeDisabled();

    fireEvent.change(input, {
      target: { value: "https://drive.google.com/file/d/abc123/view" },
    });
    expect(screen.getByText("Google Drive")).toBeInTheDocument();
    expect(submitBtn).toBeEnabled();

    fireEvent.click(submitBtn);
    expect(onSubmitUrl).toHaveBeenCalledWith(
      "https://drive.google.com/file/d/abc123/view",
      "google-drive",
    );
  });

  it("renders podcast player dock controls and forwards play/seek callbacks", () => {
    const onTogglePlay = vi.fn();
    const onSeekTrack = vi.fn();
    render(
      <ThemeModeProvider>
        <ArgyDesktopShell
          onSeekTrack={onSeekTrack}
          onTogglePlay={onTogglePlay}
          previewTrack={{
            title: "Episódio 42 — Engenharia Local",
            author: "Canal Tech",
            category: "podcast",
            currentSeconds: 1205,
            durationSeconds: 2400,
            isPlaying: false,
            playbackRate: 1.5,
          }}
        />
      </ThemeModeProvider>,
    );

    expect(
      screen.getByText("Episódio 42 — Engenharia Local"),
    ).toBeInTheDocument();
    expect(screen.getByText("-15s")).toBeInTheDocument();
    expect(screen.getByText("+30s")).toBeInTheDocument();
    expect(screen.getByText("1.5x")).toBeInTheDocument();

    fireEvent.click(
      screen.getByRole("button", { name: "Retomar reprodução" }),
    );
    expect(onTogglePlay).toHaveBeenCalledTimes(1);

    fireEvent.change(
      screen.getByRole("slider", { name: "Progresso de reprodução" }),
      { target: { value: "1500" } },
    );
    expect(onSeekTrack).toHaveBeenCalledWith(1500);
  });
});
