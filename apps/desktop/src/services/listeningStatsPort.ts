import type { ListeningRecord } from "@/domain/listeningStats";

export interface ListeningStatsPort {
  /** Soma ao mesmo dia e faixa, guardando título, autor e categoria atuais. */
  addListening(record: ListeningRecord): Promise<void>;
  /** Registros de `firstDay` (inclusive) em diante; `null` traz tudo. */
  listListening(firstDay: string | null): Promise<ListeningRecord[]>;
  clearListening(): Promise<void>;
}
