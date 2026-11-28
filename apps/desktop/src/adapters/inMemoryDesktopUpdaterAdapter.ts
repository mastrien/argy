import {
  type DesktopUpdateInfo,
  isNewerSemanticVersion,
} from "@/domain/desktopUpdateModel";
import type {
  DesktopUpdaterPort,
  UpdateDownloadProgressHandler,
} from "@/services/desktopUpdaterPort";

export interface InMemoryDesktopUpdaterOptions {
  availableUpdate?: DesktopUpdateInfo | null;
  checkError?: Error | null;
  installError?: Error | null;
  relaunchError?: Error | null;
}

export class InMemoryDesktopUpdaterAdapter implements DesktopUpdaterPort {
  private availableUpdate: DesktopUpdateInfo | null;
  private checkError: Error | null;
  private installError: Error | null;
  private relaunchError: Error | null;
  public checkCalls = 0;
  public installCalls = 0;
  public relaunchCalls = 0;

  constructor(options?: InMemoryDesktopUpdaterOptions) {
    this.availableUpdate = options?.availableUpdate ?? null;
    this.checkError = options?.checkError ?? null;
    this.installError = options?.installError ?? null;
    this.relaunchError = options?.relaunchError ?? null;
  }

  async checkForAppUpdate(): Promise<DesktopUpdateInfo | null> {
    this.checkCalls += 1;
    if (this.checkError) {
      throw this.checkError;
    }
    if (
      !this.availableUpdate ||
      !isNewerSemanticVersion(
        this.availableUpdate.currentVersion,
        this.availableUpdate.availableVersion,
      )
    ) {
      return null;
    }
    return { ...this.availableUpdate };
  }

  async downloadAndInstallAppUpdate(
    onProgress?: UpdateDownloadProgressHandler,
  ): Promise<void> {
    if (!this.availableUpdate) {
      throw new Error("Nenhuma atualização disponível para instalar.");
    }
    if (this.installError) {
      throw this.installError;
    }
    this.installCalls += 1;
    onProgress?.(0, 100);
    onProgress?.(50, 100);
    onProgress?.(100, 100);
  }

  async relaunchDesktopApp(): Promise<void> {
    if (this.relaunchError) {
      throw this.relaunchError;
    }
    this.relaunchCalls += 1;
  }
}
