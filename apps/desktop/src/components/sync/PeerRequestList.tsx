import { SmoothButton } from "@/components/smoothui/SmoothButton";
import type { PeerRequest } from "@/domain/peerTracks";

export interface PeerRequestListProps {
  requests: readonly PeerRequest[];
  onForget: (id: string) => void;
}

export function PeerRequestList({ requests, onForget }: PeerRequestListProps) {
  return (
    <ul className="flex flex-col gap-2">
      {requests.map((request) => (
        <li
          className="flex items-center justify-between gap-3 rounded-xl border border-border p-3"
          key={request.id}
        >
          <div className="min-w-0 flex-1">
            <p className="truncate text-sm font-medium">{request.title}</p>
            <PeerRequestState request={request} />
          </div>
          {request.status === "receiving" ? null : (
            <SmoothButton
              aria-label={`${forgetLabel(request)}: ${request.title}`}
              onClick={() => onForget(request.id)}
              size="sm"
              variant="ghost"
            >
              {forgetLabel(request)}
            </SmoothButton>
          )}
        </li>
      ))}
    </ul>
  );
}

function forgetLabel(request: PeerRequest): string {
  return request.status === "pending" ? "Cancelar" : "Remover";
}

function PeerRequestState({ request }: { request: PeerRequest }) {
  if (request.status === "receiving") {
    return (
      <div className="flex items-center gap-2 text-xs text-muted-foreground">
        <progress
          aria-label={`Recebendo ${request.title}`}
          className="h-1.5 flex-1 accent-primary"
          max={100}
          value={request.percent}
        />
        <span>{request.percent}%</span>
      </div>
    );
  }
  const text = {
    pending: "Esperando o celular abrir o Argy na mesma rede",
    done: "Recebida do celular",
    failed: request.message ?? "Não foi possível receber do celular.",
  }[request.status];
  return (
    <p
      className={
        request.status === "failed" ? "text-xs text-destructive" : "text-xs text-muted-foreground"
      }
    >
      {text}
    </p>
  );
}
