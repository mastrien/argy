import { dayKeyOf, type ListeningRecord } from "@/domain/listeningStats";

/** Registros fictícios dos últimos dias, para stories e testes. */
export function buildSampleListeningRecords(now: Date): ListeningRecord[] {
  const minutes = [34, 0, 62, 18, 5, 47, 25];
  return minutes.map((amount, offset) => ({
    day: dayKeyOf(new Date(now.getFullYear(), now.getMonth(), now.getDate() - offset)),
    mediaId: offset % 2 === 0 ? "m1" : "p1",
    title: offset % 2 === 0 ? "Ambient Wave" : "Episódio 12",
    author: offset % 2 === 0 ? "Studio North" : "Argy Cast",
    sourceProvider: offset % 2 === 0 ? "youtube" : "google-drive",
    category: offset % 2 === 0 ? "music" : "podcast",
    listenedMs: amount * 60_000,
  }));
}
