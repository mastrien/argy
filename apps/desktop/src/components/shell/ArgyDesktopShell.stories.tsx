import type { Meta, StoryObj } from "@storybook/react";
import { RefreshCw } from "lucide-react";
import { InMemoryDesktopLibraryAdapter } from "@/adapters/inMemoryDesktopLibraryAdapter";
import { SmoothAlert } from "@/components/smoothui/SmoothAlert";
import { SmoothButton } from "@/components/smoothui/SmoothButton";
import { ArgyDesktopShell } from "./ArgyDesktopShell";

const SAMPLE_MUSIC_COVER = `data:image/svg+xml;utf8,${encodeURIComponent(
  '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 80 80"><rect width="80" height="80" fill="#ec4899"/><circle cx="40" cy="40" r="18" fill="none" stroke="#fff" stroke-width="5"/></svg>',
)}`;

const SAMPLE_PODCAST_COVER = `data:image/svg+xml;utf8,${encodeURIComponent(
  '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 80 80"><rect width="80" height="80" fill="#0f766e"/><rect x="30" y="18" width="20" height="30" rx="10" fill="#fff"/></svg>',
)}`;

const DEMO_LIBRARY_PORT = new InMemoryDesktopLibraryAdapter({
  initialItems: [
    {
      id: "m1",
      title: "Midnight Coding Session",
      author: "Synth Lab",
      sourceUrl: "https://youtu.be/m1",
      sourceProvider: "youtube",
      durationSeconds: 245,
      category: "music",
      isCategoryManual: false,
      audioFormat: "mp3",
      bitrateKbps: 320,
      filePath: "C:/Argy/Audio/midnight.mp3",
      coverArtPath: SAMPLE_MUSIC_COVER,
      lastPositionSeconds: 0,
      createdAtEpochMs: 100,
    },
    {
      id: "p1",
      title: "Deep Dive Arquitetura Local",
      author: "Argy Cast",
      sourceUrl: "https://drive.google.com/file/d/p1/view",
      sourceProvider: "google-drive",
      durationSeconds: 3100,
      category: "podcast",
      isCategoryManual: false,
      audioFormat: "opus",
      bitrateKbps: 160,
      filePath: "C:/Argy/Audio/deep-dive.opus",
      coverArtPath: SAMPLE_PODCAST_COVER,
      lastPositionSeconds: 1320,
      createdAtEpochMs: 200,
    },
  ],
  initialPlaylists: [
    {
      id: "pl-1",
      name: "Foco Noturno",
      createdAtEpochMs: 100,
      trackIds: ["m1"],
    },
  ],
  initialDownloadJobs: [
    {
      id: "dl-1",
      sourceUrl: "https://drive.google.com/file/d/p1/view",
      sourceProvider: "google-drive",
      title: "Deep Dive Arquitetura Local",
      author: "Google Drive",
      audioFormat: "opus",
      bitrateKbps: 160,
      manualCategory: null,
      stage: "completed",
      progressPercent: 100,
      tempVideoPath: "tmp-downloads/dl-1/drive_p1.mp4",
      tempVideoBytes: 98_566_144,
      tempVideoDeleted: true,
      statusMessage: "Áudio salvo e vídeo temporário removido.",
      cancellationReason: null,
      resultMediaId: "p1",
      createdAtEpochMs: 100,
      updatedAtEpochMs: 200,
    },
  ],
});

const meta: Meta<typeof ArgyDesktopShell> = {
  title: "Shell/ArgyDesktopShell",
  component: ArgyDesktopShell,
  args: {
    libraryPort: DEMO_LIBRARY_PORT,
  },
  parameters: {
    layout: "fullscreen",
  },
};

export default meta;
type Story = StoryObj<typeof ArgyDesktopShell>;

export const ActiveTransparentDownload: Story = {
  args: {
    initialSection: "downloads",
    previewState: "progress",
    activeDownloadsCount: 2,
    previewTrack: {
      title: "Deep Dive Arquitetura Local",
      author: "Argy Cast",
      category: "podcast",
      coverArtPath: SAMPLE_PODCAST_COVER,
      currentSeconds: 1320,
      durationSeconds: 3100,
      isPlaying: true,
      playbackRate: 1.5,
    },
  },
};

export const UpdateBannerWithMusicLibrary: Story = {
  args: {
    initialSection: "music",
    previewState: "completed",
    activeDownloadsCount: 0,
    bannerAlert: (
      <SmoothAlert
        action={
          <SmoothButton color="accent" prefix={<RefreshCw />} size="sm" variant="candy">
            Atualizar
          </SmoothButton>
        }
        description="Nova versão v0.2.0 publicada no GitHub Releases."
        title="Atualização disponível para o Argy Desktop"
        variant="info"
      />
    ),
    previewTrack: {
      title: "Midnight Coding Session",
      author: "Synth Lab",
      category: "music",
      coverArtPath: SAMPLE_MUSIC_COVER,
      currentSeconds: 94,
      durationSeconds: 245,
      isPlaying: false,
      shuffleEnabled: true,
    },
  },
};

export const EmptyLibrary: Story = {
  args: {
    initialSection: "playlists",
    previewState: "empty",
    activeDownloadsCount: 0,
    libraryPort: new InMemoryDesktopLibraryAdapter(),
  },
};

export const DriveValidationError: Story = {
  args: {
    initialSection: "downloads",
    previewState: "error",
    activeDownloadsCount: 0,
  },
};
