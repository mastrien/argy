import { SmoothAlert } from "@/components/smoothui/SmoothAlert";
import type { SyncPort } from "@/services/syncPort";
import { PeerRequestList } from "./PeerRequestList";
import { usePeerOverview } from "./usePeerOverview";

/** Os downloads vindos do celular, na tela de Downloads. */
export function PeerTransfersPanel({ syncPort }: { syncPort: SyncPort }) {
  const { overview, errorMessage, forget } = usePeerOverview(syncPort);
  if (!errorMessage && !overview?.requests.length) return null;
  return (
    <section aria-label="Downloads do celular" className="flex flex-col gap-2">
      <h2 className="text-sm font-semibold">Do celular</h2>
      {errorMessage ? <SmoothAlert title={errorMessage} variant="destructive" /> : null}
      <PeerRequestList onForget={forget} requests={overview?.requests ?? []} />
    </section>
  );
}
