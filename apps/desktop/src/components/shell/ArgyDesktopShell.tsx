import { type ReactNode, useEffect, useMemo } from "react";
import { createDefaultDesktopLibraryPort } from "@/adapters/createDesktopLibraryPort";
import { TransparentDownloadsView } from "@/components/downloads/TransparentDownloadsView";
import { LibraryMediaListView } from "@/components/library/LibraryMediaListView";
import { PlaylistsManagerView } from "@/components/library/PlaylistsManagerView";
import { PlayerQueueDrawer } from "@/components/player/PlayerQueueDrawer";
import { AudioDeduplicationSection } from "@/components/dedup/AudioDeduplicationSection";
import { MusicPackagesSection } from "@/components/packages/MusicPackagesSection";
import { useMusicPackages } from "@/components/packages/useMusicPackages";
import { ListeningStatsSection } from "@/components/stats/ListeningStatsSection";
import { PeerTransfersPanel } from "@/components/sync/PeerTransfersPanel";
import { SyncPairingSection } from "@/components/sync/SyncPairingSection";
import { SyncPeerTracksSection } from "@/components/sync/SyncPeerTracksSection";
import { useMissingAudioPrompt } from "@/components/sync/useMissingAudioPrompt";
import { useSyncLibraryRefresh } from "@/components/sync/useSyncLibraryRefresh";
import { createDefaultSyncPort } from "@/adapters/syncAdapters";
import { createDefaultMusicPackagePort } from "@/adapters/musicPackageAdapters";
import { createDefaultAudioDeduplicationPort } from "@/adapters/audioDeduplicationAdapters";
import { createDefaultPlaybackInteractionPort } from "@/adapters/playbackInteractionAdapters";
import { createDefaultListeningStatsPort } from "@/adapters/tauriListeningStatsAdapter";
import { DesktopSettingsView } from "@/components/settings/DesktopSettingsView";
import { SmoothAlert } from "@/components/smoothui/SmoothAlert";
import { SmoothButton } from "@/components/smoothui/SmoothButton";
import { useOptionalDesktopThemeMode } from "@/components/theme/ThemeModeProvider";
import {
  DESKTOP_NAVIGATION_ITEMS,
  type DesktopNavigationSection,
} from "@/domain/formatDurationTimestamp";
import type { MediaCategory } from "@/domain/mediaCategorization";
import type { DesktopLibraryPort } from "@/services/desktopLibraryPort";
import type { AudioDeduplicationPort } from "@/services/audioDeduplicationPort";
import type { ListeningStatsPort } from "@/services/listeningStatsPort";
import type { MusicPackagePort } from "@/services/musicPackagePort";
import type { SyncPort } from "@/services/syncPort";
import type { PlaybackInteractionPort } from "@/services/playbackInteractionPort";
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
import { useArgyDesktopController } from "./useArgyDesktopController";
import { useDesktopPlaybackController } from "./useDesktopPlaybackController";
import { useDesktopPlayerVolume } from "./useDesktopPlayerVolume";
import { useListeningTimeTracker } from "./useListeningTimeTracker";

export type ShellPreviewState = TransparentPreviewState;

export interface ArgyDesktopShellProps {
  initialSection?: DesktopNavigationSection;
  previewState?: ShellPreviewState;
  bannerAlert?: ReactNode;
  activeDownloadsCount?: number;
  previewTrack?: PreviewPlayerTrack;
  libraryPort?: DesktopLibraryPort;
  listeningStatsPort?: ListeningStatsPort;
  musicPackagePort?: MusicPackagePort;
  audioDeduplicationPort?: AudioDeduplicationPort;
  syncPort?: SyncPort;
  playbackInteractionPort?: PlaybackInteractionPort;
  isCheckingUpdates?: boolean;
  onCheckForUpdates?: () => void;
  onSubmitUrl?: (url: string, sourceKind: "youtube" | "google-drive") => void;
  onTogglePlay?: () => void;
  onSeekTrack?: (nextSeconds: number) => void;
}

export function ArgyDesktopShell({
  initialSection = "downloads",
  previewState,
  bannerAlert,
  activeDownloadsCount,
  previewTrack,
  libraryPort,
  listeningStatsPort,
  musicPackagePort,
  audioDeduplicationPort,
  syncPort,
  playbackInteractionPort,
  isCheckingUpdates = false,
  onCheckForUpdates,
  onSubmitUrl,
  onTogglePlay,
  onSeekTrack,
}: ArgyDesktopShellProps) {
  const port = useMemo(
    () => libraryPort ?? createDefaultDesktopLibraryPort(),
    [libraryPort],
  );
  const statsPort = useMemo(
    () => listeningStatsPort ?? createDefaultListeningStatsPort(),
    [listeningStatsPort],
  );
  const interactionPort = useMemo(
    () => playbackInteractionPort ?? createDefaultPlaybackInteractionPort(),
    [playbackInteractionPort],
  );
  const deduplicationPort = useMemo(
    () => audioDeduplicationPort ?? createDefaultAudioDeduplicationPort(port),
    [audioDeduplicationPort, port],
  );
  const packagePort = useMemo(
    () => musicPackagePort ?? createDefaultMusicPackagePort(),
    [musicPackagePort],
  );
  const optionalTheme = useOptionalDesktopThemeMode();
  const setThemeAccentColor = optionalTheme?.setAccentColor;
  const ctrl = useArgyDesktopController(port, initialSection);
  const persistedAccent = ctrl.settings.accentColor;

  useEffect(() => {
    if (persistedAccent && setThemeAccentColor) {
      setThemeAccentColor(persistedAccent);
    }
  }, [persistedAccent, setThemeAccentColor]);

  const playback = useDesktopPlaybackController({
    items: ctrl.libraryItems,
    libraryPort: port,
    interactionPort,
    onItemPositionPersisted: ctrl.updateLibraryItemInPlace,
  });
  const playerVolume = useDesktopPlayerVolume();
  const phoneSyncPort = useMemo(() => syncPort ?? createDefaultSyncPort(), [syncPort]);
  const missingAudio = useMissingAudioPrompt(phoneSyncPort);
  useSyncLibraryRefresh(phoneSyncPort, () => {
    void ctrl.runLibraryMutation(async () => undefined, "Erro ao recarregar.");
  });
  const musicPackages = useMusicPackages({
    port: packagePort,
    items: ctrl.libraryItems,
    onLibraryChanged: () =>
      void ctrl.runLibraryMutation(async () => undefined, "Erro ao recarregar."),
  });
  const flushListening = useListeningTimeTracker({
    statsPort,
    track: playback.orderedQueueTracks.find((item) => item.id === playback.activeTrackId),
    isPlaying: playback.playerDockTrack?.isPlaying ?? false,
    currentSeconds: playback.playerDockTrack?.currentSeconds ?? 0,
  });

  const activeDockTrack = previewTrack ?? playback.playerDockTrack;
  const currentNav =
    DESKTOP_NAVIGATION_ITEMS.find((item) => item.id === ctrl.activeSection) ??
    DESKTOP_NAVIGATION_ITEMS[0];

  function handleUrlSubmit(
    url: string,
    sourceKind: "youtube" | "google-drive",
  ) {
    if (onSubmitUrl) {
      onSubmitUrl(url, sourceKind);
      return;
    }
    void ctrl.handleEnqueueDownload(url);
  }

  return (
    <div className="flex h-screen max-h-screen flex-col overflow-hidden bg-background text-foreground">
      <div className="flex min-h-0 flex-1 overflow-hidden">
        <DesktopSidebarNav
          activeDownloadsCount={activeDownloadsCount ?? ctrl.activeJobsCount}
          activeSection={ctrl.activeSection}
          onSelectSection={ctrl.handleSelectSection}
        />

        <main className="flex min-h-0 flex-1 flex-col gap-5 overflow-y-auto p-6">
          {bannerAlert}

          {playback.playbackError ? (
            <SmoothAlert
              action={
                <SmoothButton
                  onClick={playback.clearPlaybackError}
                  size="xs"
                  variant="ghost"
                >
                  Dispensar
                </SmoothButton>
              }
              description={playback.playbackError}
              title="Erro na reprodução de áudio"
              variant="destructive"
            />
          ) : null}

          <DesktopQuickCaptureBar
            isSubmitting={previewState === "loading" || ctrl.isEnqueuingDownload}
            onSubmitUrl={handleUrlSubmit}
          />

          <header>
            <h1 className="text-xl font-semibold tracking-tight">
              {currentNav?.label}
            </h1>
            <p className="text-xs text-muted-foreground">
              {currentNav?.description}
            </p>
          </header>

          {ctrl.activeSection === "music" || ctrl.activeSection === "podcasts" ? (
            <LibraryMediaListView
              errorMessage={ctrl.libraryError}
              isLoading={ctrl.libraryLoading}
              items={ctrl.libraryItems}
              lockedCategory={
                ctrl.activeSection === "podcasts" ? "podcast" : "music"
              }
              onAddToPlaylist={(plId, mId) =>
                void ctrl.runLibraryMutation(async () => {
                  await port.addItemToMusicPlaylist(plId, mId);
                  return undefined;
                }, "Erro ao adicionar faixa à playlist.")
              }
              onChangeCategory={(mId, cat: MediaCategory) =>
                void ctrl.runLibraryMutation(async () => {
                  await port.setLibraryItemCategory(mId, cat);
                  return undefined;
                }, "Erro ao atualizar categoria.")
              }
              onSaveMetadata={async (mId, input) => {
                ctrl.updateLibraryItemInPlace(
                  await port.updateLibraryItemMetadata(mId, input),
                );
              }}
              onDeleteItem={(mId) =>
                void ctrl.runLibraryMutation(async () => {
                  await port.deleteLibraryItem(mId);
                  return undefined;
                }, "Erro ao remover item da biblioteca.")
              }
              onEnqueueItem={(item) => playback.enqueueMediaItem(item, "end")}
              onPlayItem={(item) => {
                const sectionItems = ctrl.libraryItems.filter(
                  (entry) => entry.category === item.category,
                );
                playback.playMediaItem(item, sectionItems);
              }}
              playlists={ctrl.playlists}
              onMissingAudio={missingAudio.open}
            />
          ) : null}

          {ctrl.activeSection === "playlists" ? (
            <PlaylistsManagerView
              errorMessage={ctrl.libraryError}
              libraryItems={ctrl.libraryItems}
              onEnqueueTrack={playback.enqueueMediaItem}
              onAddTracks={async (plId, mediaIds) => {
                await port.addItemsToMusicPlaylist(plId, mediaIds);
                await ctrl.runLibraryMutation(
                  async () => plId,
                  "Erro ao atualizar a playlist.",
                );
              }}
              onCreatePlaylist={(name) =>
                void ctrl.runLibraryMutation(async () => {
                  const created = await port.createMusicPlaylist(name);
                  return created.id;
                }, "Erro ao criar playlist.")
              }
              onDeletePlaylist={(plId) =>
                void ctrl.runLibraryMutation(async () => {
                  await port.deleteMusicPlaylist(plId);
                  return ctrl.selectedPlaylistId === plId ? null : undefined;
                }, "Erro ao excluir playlist.")
              }
              onPlayPlaylist={(pl, tracks) => playback.playPlaylist(pl, tracks)}
              onPlayTrack={(item) => {
                const activePl = ctrl.playlists.find(
                  (pl) => pl.id === ctrl.selectedPlaylistId,
                );
                if (activePl) {
                  playback.playPlaylist(activePl, ctrl.playlistTracks, item.id);
                } else {
                  playback.playMediaItem(item, ctrl.playlistTracks);
                }
              }}
              onRemoveTrack={(plId, mId) =>
                void ctrl.runLibraryMutation(async () => {
                  await port.removeItemFromMusicPlaylist(plId, mId);
                  return plId;
                }, "Erro ao remover faixa da playlist.")
              }
              onSelectPlaylist={ctrl.handleSelectPlaylist}
              playlists={ctrl.playlists}
              selectedPlaylistId={ctrl.selectedPlaylistId}
              selectedTracks={ctrl.playlistTracks}
              onMissingAudio={missingAudio.open}
            />
          ) : null}

          {ctrl.activeSection === "downloads" ? (
            previewState ? (
              <TransparentDownloadPreviewPanel
                previewState={previewState}
                sectionLabel={currentNav?.label ?? "Downloads"}
              />
            ) : (
              <TransparentDownloadsView
                errorMessage={ctrl.libraryError}
                eventsByJobId={ctrl.downloadEventsByJobId}
                jobs={ctrl.downloadJobs}
                onChangeBitrate={ctrl.setDownloadBitrate}
                onChangeCategoryOverride={ctrl.setDownloadCategoryOverride}
                onChangeFormat={ctrl.setDownloadFormat}
                onDiscardTempVideo={ctrl.handleDiscardTempVideo}
                onRetryJob={ctrl.handleRetryDownload}
                onLoadJobEvents={(jobId) => void ctrl.handleLoadJobEvents(jobId)}
                selectedBitrate={ctrl.downloadBitrate}
                selectedCategoryOverride={ctrl.downloadCategoryOverride}
                selectedFormat={ctrl.downloadFormat}
              />
            )
          ) : null}

          {ctrl.activeSection === "stats" ? (
            <ListeningStatsSection
              flushListening={flushListening}
              statsPort={statsPort}
            />
          ) : null}

          {ctrl.activeSection === "downloads" ? (
            <PeerTransfersPanel syncPort={phoneSyncPort} />
          ) : null}

          {ctrl.activeSection === "settings" ? (
            <>
              <SyncPairingSection syncPort={phoneSyncPort} />
              <SyncPeerTracksSection syncPort={phoneSyncPort} />
              <MusicPackagesSection items={ctrl.libraryItems} packages={musicPackages} />
              <AudioDeduplicationSection
                items={ctrl.libraryItems}
                onLibraryChanged={() =>
                  void ctrl.runLibraryMutation(async () => undefined, "Erro ao recarregar.")
                }
                port={deduplicationPort}
              />
              <DesktopSettingsView
                errorMessage={ctrl.settingsError}
                isCheckingUpdates={isCheckingUpdates}
                onCheckForUpdates={onCheckForUpdates}
                onSaveSettings={(next) => void ctrl.handleSaveSettings(next)}
                saveStatus={ctrl.settingsStatus}
                settings={ctrl.settings}
              />
            </>
          ) : null}
        </main>
      </div>

      {missingAudio.dialog}

      {playback.isQueueOpen ? (
        <div className="mx-auto w-full max-w-6xl shrink-0 border-t border-border bg-background/95 px-4 py-2">
          <PlayerQueueDrawer
            activePlaylistName={playback.activePlaylistName}
            activeTrackId={playback.activeTrackId}
            isOpen={playback.isQueueOpen}
            onClose={playback.closeQueueDrawer}
            onRemoveTrack={playback.removeQueuedTrack}
            onSelectTrack={playback.selectQueuedTrack}
            onToggleShuffle={playback.toggleShuffle}
            shuffleEnabled={playback.shuffleEnabled}
            tracks={playback.orderedQueueTracks}
          />
        </div>
      ) : null}

      <DesktopPlayerDockPreview
        isMuted={playerVolume.isMuted}
        isQueueOpen={playback.isQueueOpen}
        onAudioEnded={playback.handleAudioEnded}
        onAudioError={playback.handleAudioError}
        onAudioTimeUpdate={playback.handleAudioTimeUpdate}
        onChangePlaybackRate={playback.changePodcastPlaybackRate}
        onChangeVolume={playerVolume.setVolume}
        onNext={() => playback.stepQueue("next")}
        onPrevious={() => playback.stepQueue("previous")}
        onSeek={onSeekTrack ?? playback.seekToSeconds}
        onSkipSeconds={playback.skipPodcastSeconds}
        onToggleMute={playerVolume.toggleMute}
        onTogglePlay={onTogglePlay ?? playback.togglePlayPause}
        onToggleQueueDrawer={playback.toggleQueueDrawer}
        onToggleShuffle={playback.toggleShuffle}
        track={activeDockTrack}
        volume={playerVolume.effectiveVolume}
      />
    </div>
  );
}
