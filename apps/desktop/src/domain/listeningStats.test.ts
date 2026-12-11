import { describe, expect, it } from "vitest";
import {
  dayKeyOf,
  firstDayOfRange,
  formatListeningDuration,
  type ListeningRecord,
  summarizeListening,
} from "./listeningStats";

const NOW = new Date(2026, 11, 11, 15, 30);

const record = (day: string, mediaId: string, listenedMs: number, extra = {}): ListeningRecord => ({
  day,
  mediaId,
  title: mediaId.toUpperCase(),
  author: "Autor",
  sourceProvider: "youtube",
  category: "music",
  listenedMs,
  ...extra,
});

describe("listeningStats", () => {
  it("builds day keys and the first day of each range", () => {
    expect(dayKeyOf(new Date(2026, 0, 5))).toBe("2026-01-05");
    expect(firstDayOfRange("week", NOW)).toBe("2026-12-05");
    expect(firstDayOfRange("month", NOW)).toBe("2026-11-12");
    expect(firstDayOfRange("all", NOW)).toBeNull();
  });

  it.each([
    [0, "0 min"],
    [30_000, "menos de 1 min"],
    [12 * 60_000, "12 min"],
    [65 * 60_000, "1 h 05 min"],
  ])("formats %i ms", (ms, label) => {
    expect(formatListeningDuration(ms)).toBe(label);
  });

  it("totals, groups and ranks, ignoring records from the future", () => {
    const summary = summarizeListening(
      [
        record("2026-12-10", "a", 1000, { title: "Antigo" }),
        record("2026-12-11", "a", 2000, { title: "Novo" }),
        record("2026-12-11", "b", 3000, { sourceProvider: "google-drive", category: "podcast" }),
        record("2026-12-12", "c", 9000),
      ],
      "week",
      NOW,
    );

    expect(summary.totalMs).toBe(6000);
    expect(summary.activeDays).toBe(2);
    expect(summary.buckets).toHaveLength(7);
    expect(summary.buckets.at(-1)).toMatchObject({ key: "2026-12-11", listenedMs: 5000, label: "S" });
    expect(summary.byProvider.map((total) => total.label)).toEqual(["Google Drive", "YouTube"]);
    expect(summary.byCategory).toEqual([
      { label: "Músicas", listenedMs: 3000 },
      { label: "Podcasts", listenedMs: 3000 },
    ]);
    expect(summary.topTracks.map((total) => total.label)).toEqual(["B", "Novo"]);
  });

  it("limits the ranking and groups the whole history by month", () => {
    const records = ["a", "b", "c", "d", "e", "f"].map((id, index) =>
      record("2026-10-01", id, 1000 + index),
    );

    const summary = summarizeListening(records, "all", NOW);

    expect(summary.topTracks).toHaveLength(5);
    expect(summary.buckets).toHaveLength(12);
    expect(summary.buckets.at(-3)).toMatchObject({ key: "2026-10", label: "out", listenedMs: 6015 });
    expect(summarizeListening([], "month", NOW).totalMs).toBe(0);
  });
});
