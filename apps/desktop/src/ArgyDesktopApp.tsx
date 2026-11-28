import { useMemo } from "react";
import { createDefaultDesktopUpdaterPort } from "./adapters/createDesktopUpdaterPort";
import {
  ArgyDesktopShell,
  type ShellPreviewState,
} from "./components/shell/ArgyDesktopShell";
import { ThemeModeProvider } from "./components/theme/ThemeModeProvider";
import { DesktopUpdateNotificationBanner } from "./components/updater/DesktopUpdateNotificationBanner";
import { useDesktopAppUpdater } from "./components/updater/useDesktopAppUpdater";
import type { DesktopUpdaterPort } from "./services/desktopUpdaterPort";

export interface ArgyDesktopAppProps {
  foundationStatus?: "empty" | "loading" | "ready" | "error";
  syncDocumentTheme?: boolean;
  updaterPort?: DesktopUpdaterPort;
  autoCheckUpdates?: boolean;
}

function mapStatusToShellPreview(
  status: NonNullable<ArgyDesktopAppProps["foundationStatus"]>,
): ShellPreviewState {
  switch (status) {
    case "empty":
      return "empty";
    case "loading":
      return "loading";
    case "error":
      return "error";
    case "ready":
      return "completed";
  }
}

export function ArgyDesktopApp({
  foundationStatus,
  syncDocumentTheme = true,
  updaterPort,
  autoCheckUpdates = true,
}: ArgyDesktopAppProps) {
  const resolvedUpdaterPort = useMemo(
    () => updaterPort ?? createDefaultDesktopUpdaterPort(),
    [updaterPort],
  );
  const updater = useDesktopAppUpdater({
    updaterPort: resolvedUpdaterPort,
    autoCheckOnMount: autoCheckUpdates,
  });

  const previewState = foundationStatus
    ? mapStatusToShellPreview(foundationStatus)
    : undefined;

  return (
    <ThemeModeProvider syncDocumentElement={syncDocumentTheme}>
      <ArgyDesktopShell
        activeDownloadsCount={foundationStatus === "loading" ? 1 : undefined}
        bannerAlert={
          <DesktopUpdateNotificationBanner
            onDismiss={updater.dismissBanner}
            onInstallUpdate={() => void updater.installAvailableUpdate()}
            onRelaunchApp={() => void updater.relaunchApp()}
            onRetryCheck={() => void updater.checkForUpdatesManual()}
            state={updater.state}
          />
        }
        initialSection="downloads"
        isCheckingUpdates={updater.state.phase === "checking"}
        onCheckForUpdates={() => void updater.checkForUpdatesManual()}
        previewState={previewState}
      />
    </ThemeModeProvider>
  );
}
