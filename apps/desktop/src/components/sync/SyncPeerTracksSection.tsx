import type { SyncPort } from "@/services/syncPort";
import { SyncPeerTracksView } from "./SyncPeerTracksView";
import { usePeerOverview } from "./usePeerOverview";

export function SyncPeerTracksSection({ syncPort }: { syncPort: SyncPort }) {
  const { overview, errorMessage, request, forget } = usePeerOverview(syncPort);
  return (
    <SyncPeerTracksView
      errorMessage={errorMessage}
      onForget={forget}
      onRequest={request}
      overview={overview}
    />
  );
}
