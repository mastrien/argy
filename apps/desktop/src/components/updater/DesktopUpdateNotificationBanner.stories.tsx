import type { Meta, StoryObj } from "@storybook/react";
import { createInitialDesktopUpdateState } from "@/domain/desktopUpdateModel";
import { DesktopUpdateNotificationBanner } from "./DesktopUpdateNotificationBanner";

const BASE_IDLE = createInitialDesktopUpdateState();

const SAMPLE_UPDATE = {
  currentVersion: "0.1.0",
  availableVersion: "0.2.0",
  releaseNotes: "Novo player local com fila, aleatório e resumo de podcasts.",
  publishedAt: "2026-11-28T20:00:00Z",
};

const meta: Meta<typeof DesktopUpdateNotificationBanner> = {
  title: "Updater/DesktopUpdateNotificationBanner",
  component: DesktopUpdateNotificationBanner,
  args: {
    onInstallUpdate: () => undefined,
    onRelaunchApp: () => undefined,
    onRetryCheck: () => undefined,
    onDismiss: () => undefined,
  },
};

export default meta;
type Story = StoryObj<typeof DesktopUpdateNotificationBanner>;

export const HiddenIdle: Story = {
  args: {
    state: BASE_IDLE,
  },
};

export const CheckingForUpdates: Story = {
  args: {
    state: {
      ...BASE_IDLE,
      phase: "checking",
      checkSource: "manual",
    },
  },
};

export const UpdateAvailableWithAction: Story = {
  args: {
    state: {
      ...BASE_IDLE,
      phase: "available",
      updateInfo: SAMPLE_UPDATE,
      checkSource: "startup",
    },
  },
};

export const DownloadingProgress: Story = {
  args: {
    state: {
      ...BASE_IDLE,
      phase: "downloading",
      updateInfo: SAMPLE_UPDATE,
      downloadedBytes: 6_400_000,
      totalBytes: 10_000_000,
      checkSource: "startup",
    },
  },
};

export const InstallingUpdate: Story = {
  args: {
    state: {
      ...BASE_IDLE,
      phase: "installing",
      updateInfo: SAMPLE_UPDATE,
      downloadedBytes: 10_000_000,
      totalBytes: 10_000_000,
      checkSource: "startup",
    },
  },
};

export const ReadyToRestart: Story = {
  args: {
    state: {
      ...BASE_IDLE,
      phase: "ready-to-restart",
      updateInfo: SAMPLE_UPDATE,
      downloadedBytes: 10_000_000,
      totalBytes: 10_000_000,
    },
  },
};

export const UpToDateConfirmation: Story = {
  args: {
    state: {
      ...BASE_IDLE,
      phase: "up-to-date",
      checkSource: "manual",
    },
  },
};

export const UpdateFailedError: Story = {
  args: {
    state: {
      ...BASE_IDLE,
      phase: "error",
      errorMessage: "Falha de rede ao consultar o endpoint do GitHub Releases.",
      checkSource: "manual",
    },
  },
};
