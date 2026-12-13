import type { PeerOverview } from "@/domain/peerTracks";
import type { SyncStatus } from "@/domain/syncStatus";

export interface SyncPort {
  getStatus(): Promise<SyncStatus>;
  setEnabled(isEnabled: boolean): Promise<SyncStatus>;
  /** Gera um token novo: o celular precisa ler o QR outra vez. */
  resetPairing(): Promise<SyncStatus>;
  /** Avisa de mudanças vindas do celular; devolve como parar de ouvir. */
  onLibraryChanged(listener: () => void): () => void;
  getPeerOverview(): Promise<PeerOverview>;
  /** O celular envia quando estiver aberto na mesma rede. */
  requestPeerTrack(mediaId: string): Promise<void>;
  /** Cancela o pedido ou o tira do histórico. */
  forgetPeerRequest(mediaId: string): Promise<void>;
}
