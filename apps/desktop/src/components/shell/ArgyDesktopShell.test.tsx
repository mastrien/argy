import { act, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { beforeEach, describe, expect, it, vi } from "vitest";
import { InMemoryDesktopLibraryAdapter } from "@/adapters/inMemoryDesktopLibraryAdapter";
import { ThemeModeProvider } from "@/components/theme/ThemeModeProvider";
import type { LibraryMediaItem } from "@/domain/mediaCategorization";
import { ArgyDesktopShell } from "./ArgyDesktopShell";

const SEED_ITEMS: readonly LibraryMediaItem[] = [
  {
    id: "m1",
    title: "Lo-Fi Sunset",
    author: "Beat Lab",
    sourceUrl: "https://youtu.be/m1",
    sourceProvider: "youtube",
    durationSeconds: 185,
    category: "music",
    isCategoryManual: false,
    audioFormat: "mp3",
    bitrateKbps: 320,
    filePath: "C:/Argy/m1.mp3",
    coverArtPath: null,
    lastPositionSeconds: 0,
    createdAtEpochMs: 100,
  },
  {
    id: "p1",
    title: "Podcast Local-First",
    author: "Argy Cast",
    sourceUrl: "https://drive.google.com/file/d/p1/view",
    sourceProvider: "google-drive",
    durationSeconds: 1840,
    category: "podcast",
    isCategoryManual: false,
    audioFormat: "opus",
    bitrateKbps: 160,
    filePath: "C:/Argy/p1.opus",
    coverArtPath: null,
    lastPositionSeconds: 320,
    createdAtEpochMs: 200,
  },
];

describe("ArgyDesktopShell", () => {
  beforeEach(() => {
    window.localStorage.clear();
    document.documentElement.classList.remove("dark");
    delete document.documentElement.dataset.accent;
  });

  it("navigates between sidebar sections, reclassifies an item, and updates player dock", async () => {
    const libraryPort = new InMemoryDesktopLibraryAdapter({
      initialItems: SEED_ITEMS,
    });
    render(
      <ThemeModeProvider>
        <ArgyDesktopShell initialSection="music" libraryPort={libraryPort} />
      </ThemeModeProvider>,
    );

    expect(screen.getByRole("heading", { name: "Músicas" })).toBeInTheDocument();
    expect(await screen.findByText("Lo-Fi Sunset")).toBeInTheDocument();

    fireEvent.click(screen.getByRole("button", { name: "Podcasts" }));
    expect(
      screen.getByRole("heading", { name: "Podcasts" }),
    ).toBeInTheDocument();
    expect(await screen.findByText("Podcast Local-First")).toBeInTheDocument();

    fireEvent.click(screen.getByRole("button", { name: "Reproduzir" }));
    expect(
      screen.getByRole("button", { name: "Pausar reprodução" }),
    ).toBeInTheDocument();

    fireEvent.click(screen.getByRole("button", { name: "Mover para Música" }));
    expect(
      await screen.findByText("Nenhum áudio encontrado"),
    ).toBeInTheDocument();

    fireEvent.click(screen.getByRole("button", { name: "Músicas" }));
    await waitFor(() => {
      expect(screen.getByText("Manual")).toBeInTheDocument();
    });
  });

  it("syncs playlistTracks before and after deleting an item from the library", async () => {
    const libraryPort = new InMemoryDesktopLibraryAdapter({
      initialItems: SEED_ITEMS,
      initialPlaylists: [
        {
          id: "pl-1",
          name: "Foco Noturno",
          createdAtEpochMs: 100,
          trackIds: ["m1"],
        },
      ],
    });
    render(
      <ThemeModeProvider>
        <ArgyDesktopShell initialSection="playlists" libraryPort={libraryPort} />
      </ThemeModeProvider>,
    );

    expect(await screen.findByText("Lo-Fi Sunset")).toBeInTheDocument();

    fireEvent.click(screen.getByRole("button", { name: "Músicas" }));
    expect(await screen.findByText("Lo-Fi Sunset")).toBeInTheDocument();
    fireEvent.click(screen.getByRole("button", { name: "Remover Lo-Fi Sunset" }));

    expect(
      await screen.findByText("Nenhum áudio encontrado"),
    ).toBeInTheDocument();

    fireEvent.click(screen.getByRole("button", { name: "Playlists" }));
    expect(
      await screen.findByText("Nenhuma faixa adicionada nesta playlist."),
    ).toBeInTheDocument();
    expect(screen.queryByText("Lo-Fi Sunset")).not.toBeInTheDocument();
  });

  it("enqueues URL submission into transparent downloads view and preserves chosen format", async () => {
    const libraryPort = new InMemoryDesktopLibraryAdapter();
    render(
      <ThemeModeProvider>
        <ArgyDesktopShell initialSection="downloads" libraryPort={libraryPort} />
      </ThemeModeProvider>,
    );

    const formatSelect = await screen.findByLabelText(
      "Formato do próximo download",
    );
    fireEvent.change(formatSelect, { target: { value: "flac" } });
    expect(formatSelect).toHaveValue("flac");

    fireEvent.change(screen.getByLabelText("URL do YouTube ou Google Drive"), {
      target: { value: "https://youtu.be/demo-track" },
    });
    fireEvent.click(
      screen.getByRole("button", { name: "Adicionar download" }),
    );

    expect(
      await screen.findByText("Exclusão do temporário confirmada"),
    ).toBeInTheDocument();
    expect(screen.getByText("Áudio YouTube Baixado")).toBeInTheDocument();
    expect(screen.getByText("FLAC Lossless")).toBeInTheDocument();
    expect(
      screen.getByLabelText("Formato do próximo download"),
    ).toHaveValue("flac");
  });

  it("displays libraryError alert when a mutation fails", async () => {
    const libraryPort = new InMemoryDesktopLibraryAdapter({
      initialItems: SEED_ITEMS,
    });
    vi.spyOn(libraryPort, "deleteLibraryItem").mockRejectedValueOnce(
      new Error("Falha ao remover do SQLite"),
    );

    render(
      <ThemeModeProvider>
        <ArgyDesktopShell initialSection="music" libraryPort={libraryPort} />
      </ThemeModeProvider>,
    );

    expect(await screen.findByText("Lo-Fi Sunset")).toBeInTheDocument();
    fireEvent.click(screen.getByRole("button", { name: "Remover Lo-Fi Sunset" }));

    expect(
      await screen.findByText("Não foi possível carregar a biblioteca local"),
    ).toBeInTheDocument();
    expect(
      screen.getByText("Falha ao remover do SQLite"),
    ).toBeInTheDocument();
  });

  it("validates URL source and submits only YouTube or Google Drive links", async () => {
    const onSubmitUrl = vi.fn();
    await act(async () => {
      render(
        <ThemeModeProvider>
          <ArgyDesktopShell
            libraryPort={new InMemoryDesktopLibraryAdapter()}
            onSubmitUrl={onSubmitUrl}
          />
        </ThemeModeProvider>,
      );
    });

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

  it("renders podcast player dock controls and forwards play/seek callbacks", async () => {
    const onTogglePlay = vi.fn();
    const onSeekTrack = vi.fn();
    await act(async () => {
      render(
        <ThemeModeProvider>
          <ArgyDesktopShell
            libraryPort={new InMemoryDesktopLibraryAdapter()}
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
    });

    expect(
      screen.getByText("Episódio 42 — Engenharia Local"),
    ).toBeInTheDocument();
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

  it("plays a playlist queue with shuffle and queue drawer removal", async () => {
    const libraryPort = new InMemoryDesktopLibraryAdapter({
      initialItems: [
        ...SEED_ITEMS,
        {
          id: "m2",
          title: "Synth Horizon",
          author: "Wave Two",
          sourceUrl: "https://youtu.be/m2",
          sourceProvider: "youtube",
          durationSeconds: 210,
          category: "music",
          isCategoryManual: false,
          audioFormat: "flac",
          bitrateKbps: 320,
          filePath: "C:/Argy/m2.flac",
          coverArtPath: null,
          lastPositionSeconds: 0,
          createdAtEpochMs: 150,
        },
      ],
      initialPlaylists: [
        {
          id: "pl-1",
          name: "Foco Noturno",
          createdAtEpochMs: 100,
          trackIds: ["m1", "m2"],
        },
      ],
    });

    render(
      <ThemeModeProvider>
        <ArgyDesktopShell initialSection="playlists" libraryPort={libraryPort} />
      </ThemeModeProvider>,
    );

    expect(await screen.findByText("Synth Horizon")).toBeInTheDocument();
    fireEvent.click(
      screen.getByRole("button", { name: "Reproduzir playlist" }),
    );

    expect(screen.getByText("Fila (2)")).toBeInTheDocument();
    expect(screen.getAllByText("Foco Noturno").length).toBeGreaterThanOrEqual(2);
    fireEvent.click(
      screen.getByRole("button", { name: "Alternar modo aleatório" }),
    );
    expect(
      screen.getByRole("button", { name: "Alternar modo aleatório" }),
    ).toHaveAttribute("aria-pressed", "true");

    fireEvent.click(
      screen.getByRole("button", { name: "Abrir fila de reprodução" }),
    );
    expect(screen.getByLabelText("Fila de reprodução")).toBeInTheDocument();
    fireEvent.click(
      screen.getByRole("button", { name: "Remover Synth Horizon da fila" }),
    );
    expect(
      screen.queryByRole("button", { name: "Remover Synth Horizon da fila" }),
    ).not.toBeInTheDocument();
  });

  it("resumes podcast from saved position, skips +30s, switches speed to 1.5x, and persists", async () => {
    const libraryPort = new InMemoryDesktopLibraryAdapter({
      initialItems: SEED_ITEMS,
    });
    const saveSpy = vi.spyOn(libraryPort, "saveMediaPlaybackPosition");

    render(
      <ThemeModeProvider>
        <ArgyDesktopShell initialSection="podcasts" libraryPort={libraryPort} />
      </ThemeModeProvider>,
    );

    expect(await screen.findByText("Podcast Local-First")).toBeInTheDocument();
    fireEvent.click(screen.getByRole("button", { name: "Reproduzir" }));

    expect(screen.getByText("Em 05:20")).toBeInTheDocument();
    fireEvent.click(screen.getByRole("button", { name: "Avançar 30 segundos" }));
    fireEvent.click(screen.getByRole("button", { name: "Velocidade 1.5x" }));

    expect(screen.getByText("Em 05:50")).toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Velocidade 1.5x" })).toHaveAttribute(
      "aria-pressed",
      "true",
    );
    await waitFor(() => {
      expect(saveSpy).toHaveBeenCalledWith("p1", 350);
    });
  });

  it("renders cover thumbnails in library and dock, locks shell viewport, and persists accent color", async () => {
    const coverDataUrl = "data:image/png;base64,iVBORw0KGgo=";
    const seedMusic = SEED_ITEMS[0];
    if (!seedMusic) {
      throw new Error("Expected SEED_ITEMS[0] to be defined");
    }
    const libraryPort = new InMemoryDesktopLibraryAdapter({
      initialItems: [
        {
          ...seedMusic,
          coverArtPath: coverDataUrl,
        },
      ],
    });
    const saveSettingsSpy = vi.spyOn(libraryPort, "saveDesktopSettings");

    const { container } = render(
      <ThemeModeProvider>
        <ArgyDesktopShell initialSection="music" libraryPort={libraryPort} />
      </ThemeModeProvider>,
    );

    const listThumb = await screen.findByRole("img", {
      name: "Capa de Lo-Fi Sunset",
    });
    expect(listThumb).toHaveAttribute("src", coverDataUrl);

    const shellRoot = container.firstElementChild;
    expect(shellRoot).toHaveClass("h-screen", "overflow-hidden");
    const dockFooter = container.querySelector("footer");
    expect(dockFooter).toHaveClass("shrink-0");

    fireEvent.click(screen.getByRole("button", { name: "Reproduzir" }));
    expect(
      screen.getAllByRole("img", { name: "Capa de Lo-Fi Sunset" }).length,
    ).toBeGreaterThanOrEqual(2);

    fireEvent.click(screen.getByRole("button", { name: "Configurações" }));
    const purpleButton = await screen.findByRole("button", {
      name: "Cor de destaque Roxo",
    });
    fireEvent.click(purpleButton);
    expect(document.documentElement.dataset.accent).toBe("purple");

    fireEvent.click(
      screen.getByRole("button", { name: "Salvar configurações" }),
    );
    await waitFor(() => {
      expect(saveSettingsSpy).toHaveBeenCalledWith(
        expect.objectContaining({ accentColor: "purple" }),
      );
    });
  });
});
