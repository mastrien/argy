import { invoke } from "@tauri-apps/api/core";
import type { ListeningRecord } from "@/domain/listeningStats";
import type { ListeningStatsPort } from "@/services/listeningStatsPort";
import { InMemoryListeningStatsAdapter } from "./inMemoryListeningStatsAdapter";
import { isTauriRuntimeAvailable } from "./tauriDesktopLibraryAdapter";

export class TauriListeningStatsAdapter implements ListeningStatsPort {
  async addListening(record: ListeningRecord): Promise<void> {
    await invoke("add_listening_time", { record });
  }

  async listListening(firstDay: string | null): Promise<ListeningRecord[]> {
    return invoke<ListeningRecord[]>("list_listening_time", { firstDay });
  }

  async clearListening(): Promise<void> {
    await invoke("clear_listening_time");
  }
}

export function createDefaultListeningStatsPort(): ListeningStatsPort {
  return isTauriRuntimeAvailable()
    ? new TauriListeningStatsAdapter()
    : new InMemoryListeningStatsAdapter();
}
