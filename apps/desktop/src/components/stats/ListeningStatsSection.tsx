import { useCallback, useEffect, useRef, useState } from "react";
import { describeDesktopCommandError } from "@/domain/describeDesktopCommandError";
import {
  firstDayOfRange,
  type ListeningSummary,
  type StatsRange,
  summarizeListening,
} from "@/domain/listeningStats";
import type { ListeningStatsPort } from "@/services/listeningStatsPort";
import { ListeningStatsView } from "./ListeningStatsView";

export interface ListeningStatsSectionProps {
  statsPort: ListeningStatsPort;
  /** Grava o que ainda está em memória antes de ler. */
  flushListening?: () => Promise<void>;
}

export function ListeningStatsSection({ statsPort, flushListening }: ListeningStatsSectionProps) {
  const [range, setRange] = useState<StatsRange>("week");
  const [summary, setSummary] = useState<ListeningSummary | null>(null);
  const [isLoading, setIsLoading] = useState(true);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);
  // Trocas rápidas de período: só a resposta mais recente vale.
  const latestRequestRef = useRef(0);

  const load = useCallback(
    async (nextRange: StatsRange) => {
      const request = ++latestRequestRef.current;
      setIsLoading(true);
      try {
        await flushListening?.();
        const now = new Date();
        const records = await statsPort.listListening(firstDayOfRange(nextRange, now));
        if (request === latestRequestRef.current) {
          setSummary(summarizeListening(records, nextRange, now));
          setErrorMessage(null);
        }
      } catch (error) {
        if (request === latestRequestRef.current) {
          setSummary(null);
          setErrorMessage(describeDesktopCommandError(error, "Falha ao ler as estatísticas."));
        }
      }
      if (request === latestRequestRef.current) {
        setIsLoading(false);
      }
    },
    [flushListening, statsPort],
  );

  useEffect(() => {
    void load(range);
  }, [load, range]);

  async function clearHistory() {
    try {
      await flushListening?.();
      await statsPort.clearListening();
      await load(range);
    } catch (error) {
      setErrorMessage(describeDesktopCommandError(error, "Falha ao apagar o histórico."));
    }
  }

  return (
    <ListeningStatsView
      errorMessage={errorMessage}
      isLoading={isLoading}
      onClearHistory={() => void clearHistory()}
      onSelectRange={setRange}
      range={range}
      summary={summary}
    />
  );
}
