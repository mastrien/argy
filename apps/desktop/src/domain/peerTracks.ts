export interface PeerTrack {
  id: string;
  title: string;
  author: string;
}

export type PeerRequestStatus = "pending" | "receiving" | "done" | "failed";

/** Um download pedido ao celular; é também o histórico dele. */
export interface PeerRequest {
  id: string;
  title: string;
  status: PeerRequestStatus;
  percent: number;
  message: string | null;
  requestedAtEpochMs: number;
}

export interface PeerOverview {
  /** Entradas sem áudio aqui. */
  onlyOnPhone: readonly PeerTrack[];
  onlyOnComputer: readonly PeerTrack[];
  requests: readonly PeerRequest[];
}

/** Enquanto algo está a caminho, vale reler de tempos em tempos. */
export function hasOpenPeerRequest(overview: PeerOverview): boolean {
  return overview.requests.some(
    (request) => request.status === "pending" || request.status === "receiving",
  );
}
