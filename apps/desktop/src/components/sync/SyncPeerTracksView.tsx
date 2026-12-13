import { ArrowDownUp, Download } from "lucide-react";
import { SmoothAlert } from "@/components/smoothui/SmoothAlert";
import { SmoothButton } from "@/components/smoothui/SmoothButton";
import type { PeerOverview, PeerTrack } from "@/domain/peerTracks";
import { PeerRequestList } from "./PeerRequestList";

export interface SyncPeerTracksViewProps {
  /** `null` enquanto carrega (ou quando a leitura falhou). */
  overview: PeerOverview | null;
  errorMessage?: string | null;
  onRequest: (id: string) => void;
  onForget: (id: string) => void;
}

export function SyncPeerTracksView({
  overview,
  errorMessage = null,
  onRequest,
  onForget,
}: SyncPeerTracksViewProps) {
  return (
    <section
      aria-labelledby="sync-peer-title"
      className="flex flex-col gap-4 rounded-2xl border border-border bg-card p-5"
    >
      <header>
        <h2 className="flex items-center gap-2 text-base font-semibold" id="sync-peer-title">
          <ArrowDownUp className="size-4" /> Músicas em um só aparelho
        </h2>
        <p className="text-xs text-muted-foreground">
          Conforme a última sincronização. O celular envia o que for pedido quando o Argy
          estiver aberto nele.
        </p>
      </header>
      {errorMessage ? <SmoothAlert title={errorMessage} variant="destructive" /> : null}
      {overview ? (
        <PeerOverviewBody onForget={onForget} onRequest={onRequest} overview={overview} />
      ) : errorMessage ? null : (
        <p className="text-sm text-muted-foreground">Carregando...</p>
      )}
    </section>
  );
}

function PeerOverviewBody({
  overview,
  onRequest,
  onForget,
}: Pick<SyncPeerTracksViewProps, "onRequest" | "onForget"> & { overview: PeerOverview }) {
  return (
    <>
      {overview.requests.length > 0 ? (
        <PeerRequestList onForget={onForget} requests={overview.requests} />
      ) : null}
      <PeerTrackGroup
        emptyText="Nada para pedir."
        tracks={overview.onlyOnPhone}
        title="Só no celular"
        renderAction={(track) => (
          <SmoothButton
            aria-label={`Pedir ao celular: ${track.title}`}
            onClick={() => onRequest(track.id)}
            prefix={<Download />}
            size="sm"
            variant="outline"
          >
            Pedir ao celular
          </SmoothButton>
        )}
      />
      <PeerTrackGroup
        emptyText="O celular tem tudo o que está aqui."
        tracks={overview.onlyOnComputer}
        title="Só neste computador"
      />
    </>
  );
}

function PeerTrackGroup({
  title,
  emptyText,
  tracks,
  renderAction,
}: {
  title: string;
  emptyText: string;
  tracks: readonly PeerTrack[];
  renderAction?: (track: PeerTrack) => React.ReactNode;
}) {
  return (
    <div className="flex flex-col gap-2">
      <h3 className="text-sm font-semibold">
        {title} ({tracks.length})
      </h3>
      {tracks.length === 0 ? <p className="text-xs text-muted-foreground">{emptyText}</p> : null}
      <ul className="flex max-h-72 flex-col gap-1 overflow-y-auto">
        {tracks.map((track) => (
          <li className="flex items-center justify-between gap-3" key={track.id}>
            <div className="min-w-0">
              <p className="truncate text-sm">{track.title}</p>
              <p className="truncate text-xs text-muted-foreground">{track.author}</p>
            </div>
            {renderAction?.(track)}
          </li>
        ))}
      </ul>
    </div>
  );
}
