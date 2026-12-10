import { useCallback, useEffect, useRef, useState } from "react";
import { DEFAULT_IN_MEMORY_SETTINGS } from "@/adapters/inMemoryDesktopLibraryAdapter";
import {
  countActiveDownloadJobs,
  type DownloadJobAuditEvent,
  type DownloadJobRecord,
} from "@/domain/downloadJobModel";
import type { DesktopNavigationSection } from "@/domain/formatDurationTimestamp";
import type {
  AudioBitrateKbps,
  AudioOutputFormat,
  DesktopAppSettings,
  LibraryMediaItem,
  MediaCategory,
  PlaylistSummary,
} from "@/domain/mediaCategorization";
import type { DesktopLibraryPort } from "@/services/desktopLibraryPort";

export function useArgyDesktopController(
  port: DesktopLibraryPort,
  initialSection: DesktopNavigationSection,
) {
  const [activeSection, setActiveSection] =
    useState<DesktopNavigationSection>(initialSection);
  const [libraryItems, setLibraryItems] = useState<LibraryMediaItem[]>([]);
  const [libraryLoading, setLibraryLoading] = useState(false);
  const [libraryError, setLibraryError] = useState<string | null>(null);
  const [playlists, setPlaylists] = useState<PlaylistSummary[]>([]);
  const [selectedPlaylistId, setSelectedPlaylistId] = useState<string | null>(
    null,
  );
  const selectedPlaylistIdRef = useRef<string | null>(null);
  const hasInitializedSettingsDefaultsRef = useRef(false);
  const [playlistTracks, setPlaylistTracks] = useState<LibraryMediaItem[]>([]);
  const [settings, setSettings] = useState<DesktopAppSettings>(
    DEFAULT_IN_MEMORY_SETTINGS,
  );
  const [settingsStatus, setSettingsStatus] = useState<
    "idle" | "saved" | "error"
  >("idle");
  const [settingsError, setSettingsError] = useState<string | null>(null);
  const [downloadJobs, setDownloadJobs] = useState<DownloadJobRecord[]>([]);
  const [downloadEventsByJobId, setDownloadEventsByJobId] = useState<
    Record<string, readonly DownloadJobAuditEvent[]>
  >({});
  const [downloadFormat, setDownloadFormat] = useState<AudioOutputFormat>("mp3");
  const [downloadBitrate, setDownloadBitrate] = useState<AudioBitrateKbps>(320);
  const [downloadCategoryOverride, setDownloadCategoryOverride] = useState<
    MediaCategory | undefined
  >(undefined);
  const [isEnqueuingDownload, setIsEnqueuingDownload] = useState(false);

  const updateLibraryItemInPlace = useCallback((updatedItem: LibraryMediaItem) => {
    setLibraryItems((previous) =>
      previous.map((item) => (item.id === updatedItem.id ? updatedItem : item)),
    );
    setPlaylistTracks((previous) =>
      previous.map((item) => (item.id === updatedItem.id ? updatedItem : item)),
    );
  }, []);

  const syncPlaylistTracks = useCallback(
    async (playlistId: string | null) => {
      if (!playlistId) {
        setPlaylistTracks([]);
        return;
      }
      setPlaylistTracks(await port.listMusicPlaylistItems(playlistId));
    },
    [port],
  );

  const refreshAllState = useCallback(
    async (preferredPlaylistId?: string | null) => {
      setLibraryLoading(true);
      setLibraryError(null);
      try {
        const [nextItems, nextPlaylists, nextSettings, nextJobs] =
          await Promise.all([
            port.listLibraryItems(),
            port.listMusicPlaylists(),
            port.getDesktopSettings(),
            port.listDownloadJobs(),
          ]);
        const candidateId =
          preferredPlaylistId !== undefined
            ? preferredPlaylistId
            : selectedPlaylistIdRef.current;
        const resolvedPlaylistId =
          candidateId && nextPlaylists.some((pl) => pl.id === candidateId)
            ? candidateId
            : (nextPlaylists[0]?.id ?? null);

        selectedPlaylistIdRef.current = resolvedPlaylistId;
        setLibraryItems(nextItems);
        setPlaylists(nextPlaylists);
        setSettings(nextSettings);
        if (!hasInitializedSettingsDefaultsRef.current) {
          hasInitializedSettingsDefaultsRef.current = true;
          setDownloadFormat(nextSettings.defaultAudioFormat);
          setDownloadBitrate(nextSettings.defaultBitrateKbps);
        }
        setDownloadJobs(nextJobs);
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
    [port, syncPlaylistTracks],
  );

  useEffect(() => {
    void refreshAllState();
  }, [refreshAllState]);

  const activeJobsCount = countActiveDownloadJobs(downloadJobs);

  useEffect(() => {
    if (activeJobsCount === 0) {
      return;
    }
    const timer = window.setInterval(() => {
      void port
        .listDownloadJobs()
        .then(async (nextJobs) => {
          setDownloadJobs(nextJobs);
          if (countActiveDownloadJobs(nextJobs) === 0) {
            await refreshAllState();
          }
        })
        .catch((error) => {
          setLibraryError(
            error instanceof Error
              ? error.message
              : "Erro ao atualizar fila de downloads.",
          );
        });
    }, 800);
    return () => window.clearInterval(timer);
  }, [activeJobsCount, port, refreshAllState]);

  async function runLibraryMutation(
    operation: () => Promise<string | null | undefined>,
    fallbackMessage: string,
  ) {
    setLibraryError(null);
    try {
      const preferredPlaylistId = await operation();
      await refreshAllState(preferredPlaylistId);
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
    selectedPlaylistIdRef.current = playlistId;
    setSelectedPlaylistId(playlistId);
    void syncPlaylistTracks(playlistId).catch((error) => {
      setLibraryError(
        error instanceof Error
          ? error.message
          : "Erro ao carregar faixas da playlist.",
      );
    });
  }

  async function handleEnqueueDownload(url: string) {
    setIsEnqueuingDownload(true);
    setLibraryError(null);
    try {
      await port.enqueueMediaDownload({
        url,
        audioFormat: downloadFormat,
        bitrateKbps: downloadBitrate,
        manualCategory: downloadCategoryOverride,
      });
      setActiveSection("downloads");
      await refreshAllState();
    } catch (error) {
      setLibraryError(
        error instanceof Error ? error.message : "Erro ao enfileirar download.",
      );
    } finally {
      setIsEnqueuingDownload(false);
    }
  }

  async function runDownloadAction(
    action: () => Promise<void>,
    fallbackMessage: string,
  ) {
    setLibraryError(null);
    let failure: string | null = null;
    try {
      await action();
    } catch (error) {
      // Erros de comandos Tauri chegam como texto, não como Error.
      failure =
        error instanceof Error ? error.message : typeof error === "string" ? error : fallbackMessage;
    }
    // O refresh limpa o erro: a mensagem é gravada depois dele.
    await refreshAllState();
    if (failure) {
      setLibraryError(failure);
    }
  }

  function handleRetryDownload(jobId: string) {
    void runDownloadAction(
      () => port.retryDownloadJob(jobId),
      "Erro ao tentar novamente.",
    );
  }

  function handleDiscardTempVideo(jobId: string) {
    void runDownloadAction(
      () => port.discardDownloadTempVideo(jobId),
      "Erro ao apagar o vídeo temporário.",
    );
  }

  async function handleLoadJobEvents(jobId: string) {
    try {
      const events = await port.listDownloadJobEvents(jobId);
      setDownloadEventsByJobId((prev) => ({ ...prev, [jobId]: events }));
    } catch (error) {
      setLibraryError(
        error instanceof Error ? error.message : "Erro ao ler histórico.",
      );
    }
  }

  async function handleSaveSettings(nextSettings: DesktopAppSettings) {
    setSettingsStatus("idle");
    setSettingsError(null);
    try {
      const saved = await port.saveDesktopSettings(nextSettings);
      setSettings(saved);
      setDownloadFormat(saved.defaultAudioFormat);
      setDownloadBitrate(saved.defaultBitrateKbps);
      setSettingsStatus("saved");
    } catch (error) {
      setSettingsStatus("error");
      setSettingsError(
        error instanceof Error ? error.message : "Erro ao salvar.",
      );
    }
  }

  return {
    activeSection,
    activeJobsCount,
    downloadBitrate,
    downloadCategoryOverride,
    downloadEventsByJobId,
    downloadFormat,
    downloadJobs,
    handleDiscardTempVideo,
    handleEnqueueDownload,
    handleLoadJobEvents,
    handleRetryDownload,
    handleSaveSettings,
    handleSelectPlaylist,
    handleSelectSection,
    isEnqueuingDownload,
    libraryError,
    libraryItems,
    libraryLoading,
    playlists,
    playlistTracks,
    runLibraryMutation,
    selectedPlaylistId,
    setDownloadBitrate,
    setDownloadCategoryOverride,
    setDownloadFormat,
    updateLibraryItemInPlace,
    settings,
    settingsError,
    settingsStatus,
  };
}
