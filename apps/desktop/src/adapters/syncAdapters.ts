import { invoke } from "@tauri-apps/api/core";
import { listen } from "@tauri-apps/api/event";
import { SYNC_OFF, SYNC_PAIRING } from "@/components/sync/sampleSyncStatus";
import type { SyncStatus } from "@/domain/syncStatus";
import type { SyncPort } from "@/services/syncPort";
import { isTauriRuntimeAvailable } from "./tauriDesktopLibraryAdapter";

export class TauriSyncAdapter implements SyncPort {
  getStatus(): Promise<SyncStatus> {
    return invoke<SyncStatus>("get_sync_status");
  }

  setEnabled(isEnabled: boolean): Promise<SyncStatus> {
    return invoke<SyncStatus>("set_sync_enabled", { isEnabled });
  }

  resetPairing(): Promise<SyncStatus> {
    return invoke<SyncStatus>("reset_sync_pairing");
  }

  onLibraryChanged(listener: () => void): () => void {
    const subscription = listen("sync-applied", () => listener());
    return () => {
      void subscription.then((unlisten) => unlisten());
    };
  }
}

/** Fora do Tauri (navegador e testes): não há servidor, só os estados. */
export class InMemorySyncAdapter implements SyncPort {
  private status: SyncStatus;
  pairingResets = 0;
  private readonly libraryListeners = new Set<() => void>();

  constructor(initialStatus: SyncStatus = SYNC_OFF) {
    this.status = initialStatus;
  }

  async getStatus(): Promise<SyncStatus> {
    return this.status;
  }

  async setEnabled(isEnabled: boolean): Promise<SyncStatus> {
    this.status = isEnabled ? SYNC_PAIRING : SYNC_OFF;
    return this.status;
  }

  async resetPairing(): Promise<SyncStatus> {
    this.pairingResets += 1;
    return this.status;
  }

  onLibraryChanged(listener: () => void): () => void {
    this.libraryListeners.add(listener);
    return () => {
      this.libraryListeners.delete(listener);
    };
  }

  /** Faz de conta que o celular sincronizou. */
  emitLibraryChanged(): void {
    this.libraryListeners.forEach((listener) => listener());
  }
}

export function createDefaultSyncPort(): SyncPort {
  return isTauriRuntimeAvailable() ? new TauriSyncAdapter() : new InMemorySyncAdapter();
}
