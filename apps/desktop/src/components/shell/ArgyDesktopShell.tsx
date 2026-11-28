import { type ReactNode, useCallback, useEffect, useMemo, useState } from "react";
import { createDefaultDesktopLibraryPort } from "@/adapters/createDesktopLibraryPort";
import { DEFAULT_IN_MEMORY_SETTINGS } from "@/adapters/inMemoryDesktopLibraryAdapter";
import { LibraryMediaListView } from "@/components/library/LibraryMediaListView";
import { PlaylistsManagerView } from "@/components/library/PlaylistsManagerView";
import { DesktopSettingsView } from "@/components/settings/DesktopSettingsView";
import {
  DESKTOP_NAVIGATION_ITEMS,
  type DesktopNavigationSection,
} from "@/domain/formatDurationTimestamp";
import type {
  DesktopAppSettings,
  LibraryMediaItem,
  MediaCategory,
  PlaylistSummary,
} from "@/domain/mediaCategorization";
import type { DesktopLibraryPort } from "@/services/desktopLibraryPort";
import {
  DesktopPlayerDockPreview,
  type PreviewPlayerTrack,
} from "./DesktopPlayerDockPreview";
import { DesktopQuickCaptureBar } from "./DesktopQuickCaptureBar";
import { DesktopSidebarNav } from "./DesktopSidebarNav";
import {
  TransparentDownloadPreviewPanel,
  type TransparentPreviewState,
} from "./TransparentDownloadPreviewPanel";

export type ShellPreviewState = TransparentPreviewState;

export interface ArgyDesktopShellProps {
  initialSection?: DesktopNavigationSection;
  previewState?: ShellPreviewState;
  bannerAlert?: ReactNode;
  activeDownloadsCount?: number;
  previewTrack?: PreviewPlayerTrack;
  libraryPort?: DesktopLibraryPort;
  onSubmitUrl?: (url: string, sourceKind: "youtube" | "google-drive") => void;
  onTogglePlay?: () => void;
  onSeekTrack?: (nextSeconds: number) => void;
}

function toPreviewTrack(item: LibraryMediaItem): PreviewPlayerTrack {
  return {
    title: item.title,
    author: item.author,
    category: item.category,
    currentSeconds: item.lastPositionSeconds,
    durationSeconds: item.durationSeconds,
    isPlaying: true,
    playbackRate: item.category === "podcast" ? 1.5 : undefined,
    shuffleEnabled: item.category === "music" ? false : undefined,
  };
}

export function ArgyDesktopShell({
  initialSection = "downloads",
  previewState = "progress",
  bannerAlert,
  activeDownloadsCount = 1,
  previewTrack,
  libraryPort,
  onSubmitUrl,
  onTogglePlay,
  onSeekTrack,
}: ArgyDesktopShellProps) {
  const port = useMemo(
    () => libraryPort ?? createDefaultDesktopLibraryPort(),
    [libraryPort],
  );

  const [activeSection, setActiveSection] =
    useState<DesktopNavigationSection>(initialSection);
  const [libraryItems, setLibraryItems] = useState<LibraryMediaItem[]>([]);
  const [libraryLoading, setLibraryLoading] = useState(false);
  const [libraryError, setLibraryError] = useState<string | null>(null);
  const [playlists, setPlaylists] = useState<PlaylistSummary[]>([]);
  const [selectedPlaylistId, setSelectedPlaylistId] = useState<string | null>(
    null,
  );
  const [playlistTracks, setPlaylistTracks] = useState<LibraryMediaItem[]>([]);
  const [settings, setSettings] = useState<DesktopAppSettings>(
    DEFAULT_IN_MEMORY_SETTINGS,
  );
  const [settingsStatus, setSettingsStatus] = useState<
    "idle" | "saved" | "error"
  >("idle");
  const [settingsError, setSettingsError] = useState<string | null>(null);
  const [selectedDockTrack, setSelectedDockTrack] = useState<
    PreviewPlayerTrack | undefined
  >(previewTrack);

  const activeDockTrack = previewTrack ?? selectedDockTrack;
  const currentNav =
    DESKTOP_NAVIGATION_ITEMS.find((item) => item.id === activeSection) ??
    DESKTOP_NAVIGATION_ITEMS[0];

  const syncPlaylistTracks = useCallback(
    async (playlistId: string | null) => {
      if (!playlistId) {
        setPlaylistTracks([]);
        return;
      }
      const tracks = await port.listMusicPlaylistItems(playlistId);
      setPlaylistTracks(tracks);
    },
    [port],
  );

  const refreshLibraryAndPlaylists = useCallback(
    async (preferredPlaylistId?: string | null) => {
      setLibraryLoading(true);
      setLibraryError(null);
      try {
        const [nextItems, nextPlaylists, nextSettings] = await Promise.all([
          port.listLibraryItems(),
          port.listMusicPlaylists(),
          port.getDesktopSettings(),
        ]);
        const candidateId =
          preferredPlaylistId !== undefined
            ? preferredPlaylistId
            : selectedPlaylistId;
        const resolvedPlaylistId =
          candidateId && nextPlaylists.some((pl) => pl.id === candidateId)
            ? candidateId
            : (nextPlaylists[0]?.id ?? null);

        setLibraryItems(nextItems);
        setPlaylists(nextPlaylists);
        setSettings(nextSettings);
        setSelectedPlaylistId(resolvedPlaylistId);
        await syncPlaylistTracks(resolvedPlaylistId);
      } catch (error) {
        setLibraryError(
          error instanceof Error ? error.message : "Erro ao carregar dados.",
        );
      } finally {
        setLibraryLoading(false);
      }
    },
    [port, selectedPlaylistId, syncPlaylistTracks],
  );

  useEffect(() => {
    void refreshLibraryAndPlaylists();
    // Initial load runs when the port adapter instance changes.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [port]);

  async function runLibraryMutation(
    operation: () => Promise<string | null | undefined>,
    fallbackMessage: string,
  ) {
    setLibraryError(null);
    try {
      const preferredPlaylistId = await operation();
      await refreshLibraryAndPlaylists(preferredPlaylistId);
    } catch (error) {
      setLibraryError(
        error instanceof Error ? error.message : fallbackMessage,
      );
    }
  }

  function handleSelectSection(nextSection: DesktopNavigationSection) {
    setActiveSection(nextSection);
    if (nextSection !== "settings") {
      setSettingsStatus("idle");
    }
  }

  function handleSelectPlaylist(playlistId: string) {
    setSelectedPlaylistId(playlistId);
    void syncPlaylistTracks(playlistId).catch((error) => {
      setLibraryError(
        error instanceof Error
          ? error.message
          : "Erro ao carregar faixas da playlist.",
      );
    });
  }

  async function handleSaveSettings(nextSettings: DesktopAppSettings) {
    setSettingsStatus("idle");
    setSettingsError(null);
    try {
      const saved = await port.saveDesktopSettings(nextSettings);
      setSettings(saved);
      setSettingsStatus("saved");
    } catch (error) {
      setSettingsStatus("error");
      setSettingsError(
        error instanceof Error ? error.message : "Erro ao salvar.",
      );
    }
  }

  return (
    <div className="flex min-h-screen flex-col bg-background text-foreground">
      <div className="flex flex-1 overflow-hidden">
        <DesktopSidebarNav
          activeDownloadsCount={activeDownloadsCount}
          activeSection={activeSection}
          onSelectSection={handleSelectSection}
        />

        <main className="flex flex-1 flex-col gap-5 overflow-y-auto p-6">
          {bannerAlert}

          <DesktopQuickCaptureBar
            isSubmitting={previewState === "loading"}
            onSubmitUrl={onSubmitUrl}
          />

          <header>
            <h1 className="text-xl font-semibold tracking-tight">
              {currentNav?.label}
            </h1>
            <p className="text-xs text-muted-foreground">
              {currentNav?.description}
            </p>
          </header>

          {activeSection === "music" || activeSection === "podcasts" ? (
            <LibraryMediaListView
              errorMessage={libraryError}
              isLoading={libraryLoading}
              items={libraryItems}
              lockedCategory={
                activeSection === "podcasts" ? "podcast" : "music"
              }
              onAddToPlaylist={(plId, mId) =>
                void runLibraryMutation(async () => {
                  await port.addItemToMusicPlaylist(plId, mId);
                  return undefined;
                }, "Erro ao adicionar faixa à playlist.")
              }
              onChangeCategory={(mId, cat: MediaCategory) =>
                void runLibraryMutation(async () => {
                  await port.setLibraryItemCategory(mId, cat);
                  return undefined;
                }, "Erro ao atualizar categoria.")
              }
              onDeleteItem={(mId) =>
                void runLibraryMutation(async () => {
                  await port.deleteLibraryItem(mId);
                  return undefined;
                }, "Erro ao remover item da biblioteca.")
              }
              onPlayItem={(item) => setSelectedDockTrack(toPreviewTrack(item))}
              playlists={playlists}
            />
          ) : null}

          {activeSection === "playlists" ? (
            <PlaylistsManagerView
              errorMessage={libraryError}
              onCreatePlaylist={(name) =>
                void runLibraryMutation(async () => {
                  const created = await port.createMusicPlaylist(name);
                  return created.id;
                }, "Erro ao criar playlist.")
              }
              onDeletePlaylist={(plId) =>
                void runLibraryMutation(async () => {
                  await port.deleteMusicPlaylist(plId);
                  return selectedPlaylistId === plId ? null : undefined;
                }, "Erro ao excluir playlist.")
              }
              onPlayTrack={(item) => setSelectedDockTrack(toPreviewTrack(item))}
              onRemoveTrack={(plId, mId) =>
                void runLibraryMutation(async () => {
                  await port.removeItemFromMusicPlaylist(plId, mId);
                  return plId;
                }, "Erro ao remover faixa da playlist.")
              }
              onSelectPlaylist={handleSelectPlaylist}
              playlists={playlists}
              selectedPlaylistId={selectedPlaylistId}
              selectedTracks={playlistTracks}
            />
          ) : null}

          {activeSection === "downloads" ? (
            <TransparentDownloadPreviewPanel
              previewState={previewState}
              sectionLabel={currentNav?.label ?? "Downloads"}
            />
          ) : null}

          {activeSection === "settings" ? (
            <DesktopSettingsView
              errorMessage={settingsError}
              onSaveSettings={(next) => void handleSaveSettings(next)}
              saveStatus={settingsStatus}
              settings={settings}
            />
          ) : null}
        </main>
      </div>

      <DesktopPlayerDockPreview
        onSeek={onSeekTrack}
        onTogglePlay={onTogglePlay}
        track={activeDockTrack}
      />
    </div>
  );
}
