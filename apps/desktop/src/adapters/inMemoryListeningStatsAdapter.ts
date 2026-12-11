import type { ListeningRecord } from "@/domain/listeningStats";
import type { ListeningStatsPort } from "@/services/listeningStatsPort";

export class InMemoryListeningStatsAdapter implements ListeningStatsPort {
  private records: ListeningRecord[];

  constructor(initialRecords: readonly ListeningRecord[] = []) {
    this.records = [...initialRecords];
  }

  async addListening(record: ListeningRecord): Promise<void> {
    const index = this.records.findIndex(
      (entry) => entry.day === record.day && entry.mediaId === record.mediaId,
    );
    const previousMs = this.records[index]?.listenedMs ?? 0;
    const merged = { ...record, listenedMs: previousMs + record.listenedMs };
    if (index < 0) {
      this.records.push(merged);
    } else {
      this.records[index] = merged;
    }
  }

  async listListening(firstDay: string | null): Promise<ListeningRecord[]> {
    return this.records.filter((record) => firstDay === null || record.day >= firstDay);
  }

  async clearListening(): Promise<void> {
    this.records = [];
  }
}
