import { useEffect, useRef } from "react";
import type { SyncPort } from "@/services/syncPort";

/** Recarrega a biblioteca quando o celular muda algo nela. */
export function useSyncLibraryRefresh(syncPort: SyncPort, refresh: () => void) {
  // A função muda a cada renderização; a inscrição não precisa mudar.
  const refreshRef = useRef(refresh);
  refreshRef.current = refresh;

  useEffect(() => syncPort.onLibraryChanged(() => refreshRef.current()), [syncPort]);
}
