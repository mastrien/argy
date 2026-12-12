import type { SyncStatus } from "@/domain/syncStatus";

export interface SyncPort {
  getStatus(): Promise<SyncStatus>;
  setEnabled(isEnabled: boolean): Promise<SyncStatus>;
  /** Gera um token novo: o celular precisa ler o QR outra vez. */
  resetPairing(): Promise<SyncStatus>;
  /** Avisa de mudanças vindas do celular; devolve como parar de ouvir. */
  onLibraryChanged(listener: () => void): () => void;
}
