import type { SyncStatus } from "@/domain/syncStatus";

export interface SyncPort {
  getStatus(): Promise<SyncStatus>;
  setEnabled(isEnabled: boolean): Promise<SyncStatus>;
  /** Gera um token novo: o celular precisa ler o QR outra vez. */
  resetPairing(): Promise<SyncStatus>;
}
