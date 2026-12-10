import { fireEvent, render, screen, waitFor } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import { InMemoryDesktopLibraryAdapter } from "@/adapters/inMemoryDesktopLibraryAdapter";
import { ThemeModeProvider } from "@/components/theme/ThemeModeProvider";
import type { DownloadJobRecord } from "@/domain/downloadJobModel";
import type { LibraryMediaItem } from "@/domain/mediaCategorization";
import { ArgyDesktopShell } from "./ArgyDesktopShell";

const RETAINED_JOB: DownloadJobRecord = {
  id: "dl-kept",
  sourceUrl: "https://youtu.be/abc",
  sourceProvider: "youtube",
  title: "Faixa Retida",
  author: "Canal",
  audioFormat: "mp3",
  bitrateKbps: 320,
  manualCategory: null,
  stage: "failed",
  progressPercent: 70,
  tempVideoPath: "tmp-downloads/dl-kept/temp.mp4",
  tempVideoBytes: 1024,
  tempVideoDeleted: false,
  statusMessage: "ffmpeg falhou. O vídeo baixado foi mantido.",
  cancellationReason: null,
  resultMediaId: null,
  createdAtEpochMs: 100,
  updatedAtEpochMs: 200,
};

function renderShell(port: InMemoryDesktopLibraryAdapter) {
  render(
    <ThemeModeProvider>
      <ArgyDesktopShell libraryPort={port} />
    </ThemeModeProvider>,
  );
}

describe("ArgyDesktopShell metadata editing", () => {
  it("updates the listed item with what the library port returns", async () => {
    const item: LibraryMediaItem = {
      id: "m1",
      title: "Antes",
      author: "Banda",
      sourceUrl: "https://youtu.be/m1",
      sourceProvider: "youtube",
      durationSeconds: 180,
      category: "music",
      isCategoryManual: false,
      audioFormat: "mp3",
      bitrateKbps: 320,
      filePath: "C:/Argy/m1.mp3",
      coverArtPath: null,
      lastPositionSeconds: 0,
      createdAtEpochMs: 100,
    };
    const port = new InMemoryDesktopLibraryAdapter({ initialItems: [item] });
    vi.spyOn(port, "updateLibraryItemMetadata").mockResolvedValue({
      ...item,
      title: "Título do banco",
    });
    render(
      <ThemeModeProvider>
        <ArgyDesktopShell initialSection="music" libraryPort={port} />
      </ThemeModeProvider>,
    );

    fireEvent.click(await screen.findByRole("button", { name: "Editar Antes" }));
    fireEvent.click(screen.getByRole("button", { name: "Salvar" }));

    expect(await screen.findByText("Título do banco")).toBeInTheDocument();
  });
});

describe("ArgyDesktopShell retained download actions", () => {
  it("retries and discards through the library port", async () => {
    const port = new InMemoryDesktopLibraryAdapter({ initialDownloadJobs: [RETAINED_JOB] });
    const retry = vi.spyOn(port, "retryDownloadJob").mockResolvedValue();
    const discard = vi.spyOn(port, "discardDownloadTempVideo").mockResolvedValue();
    renderShell(port);

    fireEvent.click(await screen.findByRole("button", { name: "Tentar novamente" }));
    fireEvent.click(screen.getByRole("button", { name: "Apagar vídeo" }));

    await waitFor(() => expect(discard).toHaveBeenCalledWith("dl-kept"));
    expect(retry).toHaveBeenCalledWith("dl-kept");
  });

  it("shows a command failure on the downloads screen", async () => {
    const port = new InMemoryDesktopLibraryAdapter({ initialDownloadJobs: [RETAINED_JOB] });
    vi.spyOn(port, "discardDownloadTempVideo").mockRejectedValue({
      code: "IO_ERROR",
      message: "arquivo em uso",
    });
    renderShell(port);

    fireEvent.click(await screen.findByRole("button", { name: "Apagar vídeo" }));

    expect(await screen.findByText("arquivo em uso")).toBeInTheDocument();
  });
});
