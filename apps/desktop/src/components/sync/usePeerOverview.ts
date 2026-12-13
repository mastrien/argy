import { useCallback, useEffect, useState } from "react";
import { describeDesktopCommandError } from "@/domain/describeDesktopCommandError";
import { hasOpenPeerRequest, type PeerOverview } from "@/domain/peerTracks";
import type { SyncPort } from "@/services/syncPort";

export const PEER_REFRESH_MS = 1_500;

/** O que falta em cada aparelho, relido enquanto há pedido a caminho. */
export function usePeerOverview(syncPort: SyncPort) {
  const [overview, setOverview] = useState<PeerOverview | null>(null);
  // Separados: uma releitura que dá certo não apaga a recusa de um pedido.
  const [loadError, setLoadError] = useState<string | null>(null);
  const [actionError, setActionError] = useState<string | null>(null);

  const reload = useCallback(async () => {
    try {
      setOverview(await syncPort.getPeerOverview());
      setLoadError(null);
    } catch (error) {
      setLoadError(describeDesktopCommandError(error, "Falha ao ler os pedidos."));
    }
  }, [syncPort]);

  const change = useCallback(
    async (action: () => Promise<void>) => {
      setActionError(null);
      try {
        await action();
      } catch (error) {
        setActionError(describeDesktopCommandError(error, "Falha ao mudar o pedido."));
      }
      await reload();
    },
    [reload],
  );

  useEffect(() => {
    void reload();
    // Uma sincronização muda o que falta de cada lado.
    return syncPort.onLibraryChanged(() => void reload());
  }, [reload, syncPort]);

  const isWaiting = overview !== null && hasOpenPeerRequest(overview);
  useEffect(() => {
    if (!isWaiting) return;
    const timer = window.setInterval(() => void reload(), PEER_REFRESH_MS);
    return () => window.clearInterval(timer);
  }, [isWaiting, reload]);

  return {
    overview,
    errorMessage: actionError ?? loadError,
    request: (id: string) => void change(() => syncPort.requestPeerTrack(id)),
    forget: (id: string) => void change(() => syncPort.forgetPeerRequest(id)),
  };
}
