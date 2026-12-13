import { Trash2 } from "lucide-react";
import { useState } from "react";
import { SmoothAlert } from "@/components/smoothui/SmoothAlert";
import { SmoothAnimatedTabs } from "@/components/smoothui/SmoothAnimatedTabs";
import { SmoothButton } from "@/components/smoothui/SmoothButton";
import {
  formatListeningDuration,
  type ListeningSummary,
  STATS_RANGES,
  type StatsRange,
} from "@/domain/listeningStats";
import { ListeningBarChart } from "./ListeningBarChart";
import { RankedTotalBars } from "./RankedTotalBars";

export interface ListeningStatsViewProps {
  range: StatsRange;
  /** `null` enquanto a primeira leitura não chega. */
  summary: ListeningSummary | null;
  isLoading?: boolean;
  errorMessage?: string | null;
  initialConfirmingClear?: boolean;
  onSelectRange: (range: StatsRange) => void;
  onClearHistory: () => void;
}

export function ListeningStatsView({
  range,
  summary,
  isLoading = false,
  errorMessage = null,
  initialConfirmingClear = false,
  onSelectRange,
  onClearHistory,
}: ListeningStatsViewProps) {
  return (
    <section className="flex flex-col gap-4" aria-busy={isLoading}>
      <div className="flex flex-wrap items-center justify-between gap-3">
        <SmoothAnimatedTabs
          activeId={range}
          ariaLabel="Período das estatísticas"
          items={STATS_RANGES.map(({ id, label }) => ({ id, label }))}
          onChange={onSelectRange}
        />
        <ClearHistoryButton
          initialConfirming={initialConfirmingClear}
          onConfirm={onClearHistory}
        />
      </div>
      {errorMessage ? (
        <SmoothAlert
          description={errorMessage}
          title="Erro nas estatísticas"
          variant="destructive"
        />
      ) : null}
      {/* Sem leitura não dá para afirmar que nada foi ouvido. */}
      {errorMessage && !summary ? null : (
        <StatsContent isLoading={isLoading} summary={summary} />
      )}
    </section>
  );
}

function ClearHistoryButton({
  initialConfirming,
  onConfirm,
}: {
  initialConfirming: boolean;
  onConfirm: () => void;
}) {
  const [isConfirming, setIsConfirming] = useState(initialConfirming);
  if (!isConfirming) {
    return (
      <SmoothButton
        onClick={() => setIsConfirming(true)}
        prefix={<Trash2 />}
        size="sm"
        variant="ghost"
      >
        Apagar histórico
      </SmoothButton>
    );
  }
  return (
    <div className="flex flex-wrap items-center gap-2">
      <span className="text-xs text-muted-foreground">
        Apagar o tempo ouvido? As mídias não são afetadas. O que se ouviu no celular pareado
        volta na próxima sincronização.
      </span>
      <SmoothButton autoFocus onClick={() => setIsConfirming(false)} size="sm" variant="ghost">
        Cancelar
      </SmoothButton>
      <SmoothButton
        color="destructive"
        onClick={(event) => {
          // O segundo clique de um clique duplo não pode confirmar.
          if (event.detail <= 1) {
            setIsConfirming(false);
            onConfirm();
          }
        }}
        size="sm"
        variant="soft"
      >
        Apagar
      </SmoothButton>
    </div>
  );
}

function StatsContent({
  summary,
  isLoading,
}: Pick<ListeningStatsViewProps, "summary" | "isLoading">) {
  if (!summary || summary.totalMs === 0) {
    return (
      <p className="rounded-2xl border border-dashed border-border bg-card/60 p-10 text-center text-sm text-muted-foreground">
        {isLoading ? "Carregando estatísticas..." : "Nada ouvido neste período ainda."}
      </p>
    );
  }
  return (
    <div className="flex flex-col gap-5 rounded-2xl border border-border bg-card p-4">
      <div>
        <p className="text-3xl font-semibold text-foreground">
          {formatListeningDuration(summary.totalMs)}
        </p>
        <p className="text-xs text-muted-foreground">
          em {summary.activeDays} {summary.activeDays === 1 ? "dia" : "dias"} com reprodução
        </p>
      </div>
      <ListeningBarChart buckets={summary.buckets} />
      <RankedTotalBars title="Por origem" totals={summary.byProvider} />
      <RankedTotalBars title="Por categoria" totals={summary.byCategory} />
      <RankedTotalBars title="Mais ouvidas" totals={summary.topTracks} />
    </div>
  );
}
