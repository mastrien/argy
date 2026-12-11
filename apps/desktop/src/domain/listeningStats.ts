import type { MediaCategory, MediaSourceProvider } from "./mediaCategorization";

/** Tempo ouvido de uma faixa num dia; sobrevive à exclusão da mídia. */
export interface ListeningRecord {
  /** `AAAA-MM-DD` no fuso do computador. */
  day: string;
  mediaId: string;
  title: string;
  author: string;
  sourceProvider: MediaSourceProvider;
  category: MediaCategory;
  listenedMs: number;
}

export type StatsRange = "week" | "month" | "all";

export const STATS_RANGES: ReadonlyArray<{ id: StatsRange; label: string; days: number | null }> = [
  { id: "week", label: "7 dias", days: 7 },
  { id: "month", label: "30 dias", days: 30 },
  { id: "all", label: "Tudo", days: null },
];

export interface ChartBucket {
  key: string;
  label: string;
  description: string;
  listenedMs: number;
  showsLabel: boolean;
}

export interface RankedTotal {
  label: string;
  detail?: string;
  listenedMs: number;
}

export interface ListeningSummary {
  totalMs: number;
  activeDays: number;
  buckets: ChartBucket[];
  byProvider: RankedTotal[];
  byCategory: RankedTotal[];
  topTracks: RankedTotal[];
}

const TOP_TRACKS_LIMIT = 5;
const MONTHLY_BUCKETS = 12;
const WEEKDAY_LETTERS = ["D", "S", "T", "Q", "Q", "S", "S"];
const MONTH_NAMES = [
  "jan", "fev", "mar", "abr", "mai", "jun",
  "jul", "ago", "set", "out", "nov", "dez",
];

export function dayKeyOf(moment: Date): string {
  const month = String(moment.getMonth() + 1).padStart(2, "0");
  const day = String(moment.getDate()).padStart(2, "0");
  return `${moment.getFullYear()}-${month}-${day}`;
}

function daysBefore(now: Date, offset: number): Date {
  return new Date(now.getFullYear(), now.getMonth(), now.getDate() - offset);
}

/** Primeiro dia incluído no período, ou `null` para todo o histórico. */
export function firstDayOfRange(range: StatsRange, now: Date): string | null {
  const days = STATS_RANGES.find((option) => option.id === range)?.days ?? null;
  return days === null ? null : dayKeyOf(daysBefore(now, days - 1));
}

export function formatListeningDuration(milliseconds: number): string {
  const minutes = Math.floor(milliseconds / 60_000);
  if (minutes < 1) {
    return milliseconds <= 0 ? "0 min" : "menos de 1 min";
  }
  if (minutes < 60) {
    return `${minutes} min`;
  }
  return `${Math.floor(minutes / 60)} h ${String(minutes % 60).padStart(2, "0")} min`;
}

function sumBy(
  records: readonly ListeningRecord[],
  keyOf: (record: ListeningRecord) => string,
): Map<string, number> {
  const totals = new Map<string, number>();
  for (const record of records) {
    const key = keyOf(record);
    totals.set(key, (totals.get(key) ?? 0) + record.listenedMs);
  }
  return totals;
}

// Empate resolvido pelo nome, para a ordem não mudar entre aberturas da tela.
function sortTotals(totals: readonly RankedTotal[]): RankedTotal[] {
  return totals
    .filter((total) => total.listenedMs > 0)
    .sort((a, b) => b.listenedMs - a.listenedMs || a.label.localeCompare(b.label));
}

function rank(
  records: readonly ListeningRecord[],
  labelOf: (record: ListeningRecord) => string,
): RankedTotal[] {
  const totals = [...sumBy(records, labelOf)];
  return sortTotals(totals.map(([label, listenedMs]) => ({ label, listenedMs })));
}

function rankTracks(records: readonly ListeningRecord[]): RankedTotal[] {
  const totals = sumBy(records, (record) => record.mediaId);
  const latest = new Map<string, ListeningRecord>();
  for (const record of records) {
    const known = latest.get(record.mediaId);
    if (!known || record.day >= known.day) {
      latest.set(record.mediaId, record);
    }
  }
  const tracks = [...latest.values()].map((record) => ({
    label: record.title,
    detail: record.author || undefined,
    listenedMs: totals.get(record.mediaId) ?? 0,
  }));
  return sortTotals(tracks).slice(0, TOP_TRACKS_LIMIT);
}

function dailyBuckets(perDay: Map<string, number>, length: number, now: Date): ChartBucket[] {
  return Array.from({ length }, (_, index) => {
    const offset = length - 1 - index;
    const day = daysBefore(now, offset);
    const key = dayKeyOf(day);
    return {
      key,
      label: length <= 7 ? (WEEKDAY_LETTERS[day.getDay()] ?? "") : String(day.getDate()),
      description: `${day.getDate()} de ${MONTH_NAMES[day.getMonth()]}`,
      listenedMs: perDay.get(key) ?? 0,
      showsLabel: length <= 7 || offset % 5 === 0,
    };
  });
}

function monthlyBuckets(records: readonly ListeningRecord[], now: Date): ChartBucket[] {
  const perMonth = sumBy(records, (record) => record.day.slice(0, 7));
  return Array.from({ length: MONTHLY_BUCKETS }, (_, index) => {
    const back = MONTHLY_BUCKETS - 1 - index;
    const month = new Date(now.getFullYear(), now.getMonth() - back, 1);
    const key = dayKeyOf(month).slice(0, 7);
    const label = MONTH_NAMES[month.getMonth()] ?? "";
    return {
      key,
      label,
      description: `${label} de ${month.getFullYear()}`,
      listenedMs: perMonth.get(key) ?? 0,
      showsLabel: true,
    };
  });
}

/** `allRecords` já vem filtrado pelo período; `now` define o fim do gráfico. */
export function summarizeListening(
  allRecords: readonly ListeningRecord[],
  range: StatsRange,
  now: Date,
): ListeningSummary {
  // Relógio corrigido para trás deixa registros "do futuro", sem barra.
  const today = dayKeyOf(now);
  const records = allRecords.filter((record) => record.day <= today);
  const perDay = sumBy(records, (record) => record.day);
  const days = STATS_RANGES.find((option) => option.id === range)?.days ?? null;
  return {
    totalMs: records.reduce((total, record) => total + record.listenedMs, 0),
    activeDays: [...perDay.values()].filter((ms) => ms > 0).length,
    buckets: days === null ? monthlyBuckets(records, now) : dailyBuckets(perDay, days, now),
    byProvider: rank(records, (r) => (r.sourceProvider === "youtube" ? "YouTube" : "Google Drive")),
    byCategory: rank(records, (r) => (r.category === "podcast" ? "Podcasts" : "Músicas")),
    topTracks: rankTracks(records),
  };
}
