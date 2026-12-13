import { invoke } from "@tauri-apps/api/core";
import { listen } from "@tauri-apps/api/event";
import { EMPTY_PEER_OVERVIEW } from "@/components/sync/samplePeerOverview";
import { SYNC_OFF, SYNC_PAIRING } from "@/components/sync/sampleSyncStatus";
import type { PeerOverview } from "@/domain/peerTracks";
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

  getPeerOverview(): Promise<PeerOverview> {
    return invoke<PeerOverview>("get_peer_overview");
  }

  async requestPeerTrack(mediaId: string): Promise<void> {
    await invoke("request_peer_track", { mediaId });
  }

  async forgetPeerRequest(mediaId: string): Promise<void> {
    await invoke("forget_peer_request", { mediaId });
  }
}

/** Fora do Tauri (navegador e testes): não há servidor, só os estados. */
export class InMemorySyncAdapter implements SyncPort {
  private status: SyncStatus;
  pairingResets = 0;
  peerOverview: PeerOverview = EMPTY_PEER_OVERVIEW;
  requestFailure: string | null = null;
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

  async getPeerOverview(): Promise<PeerOverview> {
    return this.peerOverview;
  }

  async requestPeerTrack(mediaId: string): Promise<void> {
    if (this.requestFailure) throw new Error(this.requestFailure);
    const track = this.peerOverview.onlyOnPhone.find((item) => item.id === mediaId);
    if (!track) return;
    const request = {
      id: track.id,
      title: track.title,
      status: "pending" as const,
      percent: 0,
      message: null,
      requestedAtEpochMs: Date.now(),
    };
    this.peerOverview = {
      ...this.peerOverview,
      onlyOnPhone: this.peerOverview.onlyOnPhone.filter((item) => item.id !== mediaId),
      requests: [request, ...this.peerOverview.requests],
    };
  }

  async forgetPeerRequest(mediaId: string): Promise<void> {
    this.peerOverview = {
      ...this.peerOverview,
      requests: this.peerOverview.requests.filter((item) => item.id !== mediaId),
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
