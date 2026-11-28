import { useCallback, useEffect, useState } from "react";
import {
  createInitialDesktopUpdateState,
  type DesktopUpdateState,
} from "@/domain/desktopUpdateModel";
import type { DesktopUpdaterPort } from "@/services/desktopUpdaterPort";

export interface UseDesktopAppUpdaterOptions {
  updaterPort: DesktopUpdaterPort;
  autoCheckOnMount?: boolean;
}

export function useDesktopAppUpdater({
  updaterPort,
  autoCheckOnMount = true,
}: UseDesktopAppUpdaterOptions) {
  const [state, setState] = useState<DesktopUpdateState>(
    createInitialDesktopUpdateState,
  );

  const runCheck = useCallback(
    async (source: "startup" | "manual") => {
      setState((prev) => ({
        ...prev,
        phase: "checking",
        errorMessage: null,
        isDismissed: false,
        checkSource: source,
      }));
      try {
        const info = await updaterPort.checkForAppUpdate();
        if (!info) {
          setState({
            phase: source === "manual" ? "up-to-date" : "idle",
            updateInfo: null,
            downloadedBytes: 0,
            totalBytes: null,
            errorMessage: null,
            isDismissed: false,
            checkSource: source,
          });
          return;
        }
        setState({
          phase: "available",
          updateInfo: info,
          downloadedBytes: 0,
          totalBytes: null,
          errorMessage: null,
          isDismissed: false,
          checkSource: source,
        });
      } catch (err) {
        setState({
          phase: source === "startup" ? "idle" : "error",
          updateInfo: null,
          downloadedBytes: 0,
          totalBytes: null,
          errorMessage:
            err instanceof Error
              ? err.message
              : "Falha ao verificar atualizações.",
          isDismissed: false,
          checkSource: source,
        });
      }
    },
    [updaterPort],
  );

  useEffect(() => {
    if (!autoCheckOnMount) {
      return;
    }
    void runCheck("startup");
  }, [autoCheckOnMount, runCheck]);

  const checkForUpdatesManual = useCallback(async () => {
    await runCheck("manual");
  }, [runCheck]);

  const installAvailableUpdate = useCallback(async () => {
    setState((prev) => ({
      ...prev,
      phase: "downloading",
      downloadedBytes: 0,
      totalBytes: null,
      errorMessage: null,
    }));
    try {
      await updaterPort.downloadAndInstallAppUpdate((downloaded, total) => {
        setState((prev) => ({
          ...prev,
          phase:
            total !== null && total > 0 && downloaded >= total
              ? "installing"
              : "downloading",
          downloadedBytes: downloaded,
          totalBytes: total,
        }));
      });
      setState((prev) => ({
        ...prev,
        phase: "ready-to-restart",
        errorMessage: null,
      }));
    } catch (err) {
      setState((prev) => ({
        ...prev,
        phase: "error",
        errorMessage:
          err instanceof Error
            ? err.message
            : "Falha ao instalar atualização.",
      }));
    }
  }, [updaterPort]);

  const relaunchApp = useCallback(async () => {
    try {
      await updaterPort.relaunchDesktopApp();
    } catch (err) {
      setState((prev) => ({
        ...prev,
        phase: "error",
        errorMessage:
          err instanceof Error ? err.message : "Falha ao reiniciar aplicativo.",
      }));
    }
  }, [updaterPort]);

  const dismissBanner = useCallback(() => {
    setState((prev) => ({ ...prev, isDismissed: true }));
  }, []);

  return {
    state,
    checkForUpdatesManual,
    installAvailableUpdate,
    relaunchApp,
    dismissBanner,
  };
}
