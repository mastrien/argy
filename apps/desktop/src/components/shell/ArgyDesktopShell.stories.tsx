import type { Meta, StoryObj } from "@storybook/react";
import { RefreshCw } from "lucide-react";
import { SmoothAlert } from "@/components/smoothui/SmoothAlert";
import { SmoothButton } from "@/components/smoothui/SmoothButton";
import { ThemeModeProvider } from "@/components/theme/ThemeModeProvider";
import { ArgyDesktopShell } from "./ArgyDesktopShell";

const meta: Meta<typeof ArgyDesktopShell> = {
  title: "Shell/ArgyDesktopShell",
  component: ArgyDesktopShell,
  parameters: {
    layout: "fullscreen",
  },
  decorators: [
    (Story) => (
      <ThemeModeProvider>
        <Story />
      </ThemeModeProvider>
    ),
  ],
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
      currentSeconds: 1320,
      durationSeconds: 3100,
      isPlaying: true,
      playbackRate: 1.5,
    },
  },
};

export const UpdateBannerWithMusicDock: Story = {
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
  },
};

export const DriveValidationError: Story = {
  args: {
    initialSection: "downloads",
    previewState: "error",
    activeDownloadsCount: 0,
  },
};
