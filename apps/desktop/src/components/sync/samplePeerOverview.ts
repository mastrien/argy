import type { PeerOverview, PeerRequest } from "@/domain/peerTracks";

export const EMPTY_PEER_OVERVIEW: PeerOverview = {
  onlyOnPhone: [],
  onlyOnComputer: [],
  requests: [],
};

export function samplePeerRequest(overrides: Partial<PeerRequest> = {}): PeerRequest {
  return {
    id: "media-1",
    title: "Gravação do ensaio",
    status: "pending",
    percent: 0,
    message: null,
    requestedAtEpochMs: 1,
    ...overrides,
  };
}

export const SAMPLE_PEER_OVERVIEW: PeerOverview = {
  onlyOnPhone: [{ id: "media-2", title: "Podcast da viagem", author: "Canal do celular" }],
  onlyOnComputer: [{ id: "media-3", title: "Show completo", author: "Banda" }],
  requests: [
    samplePeerRequest(),
    samplePeerRequest({ id: "media-4", title: "Aula 3", status: "receiving", percent: 42 }),
    samplePeerRequest({ id: "media-5", title: "Entrevista", status: "done", percent: 100 }),
    samplePeerRequest({
      id: "media-6",
      title: "Mix antigo",
      status: "failed",
      message: "O envio do celular não chegou inteiro.",
    }),
  ],
};
