import { relaunch } from "@tauri-apps/plugin-process";
import { check, type DownloadEvent, type Update } from "@tauri-apps/plugin-updater";
import type { DesktopUpdateInfo } from "@/domain/desktopUpdateModel";
import type {
  DesktopUpdaterPort,
  UpdateDownloadProgressHandler,
} from "@/services/desktopUpdaterPort";

export class TauriDesktopUpdaterAdapter implements DesktopUpdaterPort {
  private pendingUpdate: Update | null = null;
  private activeCheckPromise: Promise<DesktopUpdateInfo | null> | null = null;

  async checkForAppUpdate(): Promise<DesktopUpdateInfo | null> {
    if (this.activeCheckPromise) {
      return this.activeCheckPromise;
    }

    const request = this.performCheck();
    this.activeCheckPromise = request;
    try {
      return await request;
    } finally {
      if (this.activeCheckPromise === request) {
        this.activeCheckPromise = null;
      }
    }
  }

  private async performCheck(): Promise<DesktopUpdateInfo | null> {
    if (this.pendingUpdate) {
      try {
        await this.pendingUpdate.close();
      } catch {
        // Best-effort cleanup of a previous unused native update resource.
      }
      this.pendingUpdate = null;
    }

    const update = await check();
    if (!update) {
      return null;
    }
    this.pendingUpdate = update;

    return {
      currentVersion: update.currentVersion,
      availableVersion: update.version,
      releaseNotes: update.body ?? null,
      publishedAt: update.date ?? null,
    };
  }

  async downloadAndInstallAppUpdate(
    onProgress?: UpdateDownloadProgressHandler,
  ): Promise<void> {
    if (!this.pendingUpdate) {
      throw new Error(
        "Nenhuma atualização pendente foi carregada antes da instalação.",
      );
    }

    let downloadedBytes = 0;
    let totalBytes: number | null = null;

    await this.pendingUpdate.downloadAndInstall((event: DownloadEvent) => {
      if (event.event === "Started") {
        totalBytes = event.data.contentLength ?? null;
        onProgress?.(0, totalBytes);
        return;
      }
      if (event.event === "Progress") {
        downloadedBytes += event.data.chunkLength;
        onProgress?.(downloadedBytes, totalBytes);
        return;
      }
      onProgress?.(totalBytes ?? downloadedBytes, totalBytes);
    });

    this.pendingUpdate = null;
  }

  async relaunchDesktopApp(): Promise<void> {
    await relaunch();
  }
}
