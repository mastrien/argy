import type { DesktopUpdateInfo } from "@/domain/desktopUpdateModel";

export type UpdateDownloadProgressHandler = (
  downloadedBytes: number,
  totalBytes: number | null,
) => void;

export interface DesktopUpdaterPort {
  checkForAppUpdate(): Promise<DesktopUpdateInfo | null>;
  downloadAndInstallAppUpdate(
    onProgress?: UpdateDownloadProgressHandler,
  ): Promise<void>;
  relaunchDesktopApp(): Promise<void>;
}
