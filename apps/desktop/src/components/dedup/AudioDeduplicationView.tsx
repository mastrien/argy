import { CopyCheck } from "lucide-react";
import { useState } from "react";
import { SmoothAlert } from "@/components/smoothui/SmoothAlert";
import { SmoothButton } from "@/components/smoothui/SmoothButton";
import { SmoothProgressBar } from "@/components/smoothui/SmoothProgressBar";
import { planDuplicateRemovals, reclaimableBytes } from "@/domain/audioDuplicates";
import { formatBytesCompact } from "@/domain/downloadJobModel";
import { DuplicateGroupList } from "./DuplicateGroupList";
import type { DeduplicationState } from "./useAudioDeduplication";

export interface AudioDeduplicationViewProps {
  state: DeduplicationState;
  keptBySourceKey: Readonly<Record<string, string>>;
  libraryCount: number;
  onScan: () => void;
  onCancel: () => void;
  onKeep: (sourceKey: string, mediaId: string) => void;
  onRemove: () => void;
  onClose: () => void;
}

export function AudioDeduplicationView(props: AudioDeduplicationViewProps) {
  return (
    <section
      aria-label="Deduplicar músicas"
      className="flex flex-col gap-3 rounded-2xl border border-border bg-card p-4"
    >
      <div>
        <h2 className="text-sm font-semibold text-foreground">Deduplicar músicas</h2>
        <p className="text-xs text-muted-foreground">
          Encontra cópias baixadas do mesmo link (YouTube ou Google Drive), mesmo em formatos ou
          playlists diferentes.
        </p>
      </div>
      <DeduplicationStep {...props} />
    </section>
  );
}

function DeduplicationStep(props: AudioDeduplicationViewProps) {
  const { state } = props;
  if (state.phase === "idle") {
    return (
      <>
        {state.errorMessage ? (
          <SmoothAlert
            description={state.errorMessage}
            title="Não foi possível verificar"
            variant="destructive"
          />
        ) : null}
        <SmoothButton
          className="self-start"
          disabled={props.libraryCount === 0}
          onClick={props.onScan}
          prefix={<CopyCheck />}
          size="sm"
          variant="outline"
        >
          Verificar duplicatas
        </SmoothButton>
      </>
    );
  }
  if (state.phase === "scanning" || state.phase === "removing") {
    const label = state.phase === "scanning" ? "Verificando links" : "Removendo cópias";
    return (
      <>
        <SmoothProgressBar
          label={`${label}: ${state.done} de ${state.total}`}
          value={(100 * state.done) / Math.max(1, state.total)}
        />
        <SmoothButton className="self-start" onClick={props.onCancel} size="sm" variant="ghost">
          Cancelar
        </SmoothButton>
      </>
    );
  }
  return state.phase === "review" ? <ReviewStep {...props} /> : <DoneStep {...props} />;
}

function ReviewStep({
  state,
  keptBySourceKey,
  onKeep,
  onRemove,
  onClose,
}: AudioDeduplicationViewProps) {
  const [isConfirming, setIsConfirming] = useState(false);
  if (state.phase !== "review") {
    return null;
  }
  const count = planDuplicateRemovals(state.groups, keptBySourceKey).length;
  const freed = formatBytesCompact(reclaimableBytes(state.groups, keptBySourceKey));
  return (
    <>
      <p className="text-xs text-muted-foreground">
        {count === 0
          ? "Nenhuma música duplicada encontrada."
          : `${count} cópias a remover, liberando ${freed}.`}
        {state.unreadableCount > 0
          ? ` ${state.unreadableCount} faixas não puderam ser verificadas.`
          : ""}
      </p>
      <DuplicateGroupList
        groups={state.groups}
        keptBySourceKey={keptBySourceKey}
        onKeep={onKeep}
      />
      {isConfirming ? (
        <p className="text-xs text-foreground">
          Os arquivos das cópias serão apagados do disco. As playlists passam a usar a mantida.
        </p>
      ) : null}
      <div className="flex flex-wrap gap-2">
        <SmoothButton
          onClick={() => (isConfirming ? setIsConfirming(false) : onClose())}
          size="sm"
          variant="ghost"
        >
          {isConfirming || count > 0 ? "Cancelar" : "Fechar"}
        </SmoothButton>
        {count > 0 ? (
          <SmoothButton
            color="destructive"
            onClick={(event) => {
              // O segundo clique de um clique duplo não pode confirmar.
              if (event.detail <= 1) {
                if (isConfirming) {
                  onRemove();
                } else {
                  setIsConfirming(true);
                }
              }
            }}
            size="sm"
            variant="soft"
          >
            {isConfirming ? "Confirmar remoção" : `Remover duplicatas (${count})`}
          </SmoothButton>
        ) : null}
      </div>
    </>
  );
}

function DoneStep({ state, onClose }: AudioDeduplicationViewProps) {
  if (state.phase !== "done") {
    return null;
  }
  return (
    <>
      <p className="text-sm text-foreground" role="status">
        {state.removedCount} cópias removidas, {formatBytesCompact(state.freedBytes)} liberados.
      </p>
      {state.failures.length > 0 ? (
        <SmoothAlert
          description={state.failures.join(" | ")}
          title="Algumas cópias ficaram"
          variant="destructive"
        />
      ) : null}
      <SmoothButton className="self-start" onClick={onClose} size="sm" variant="outline">
        Fechar
      </SmoothButton>
    </>
  );
}
