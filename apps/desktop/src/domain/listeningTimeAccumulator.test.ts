import { describe, expect, it } from "vitest";
import { buildPickerSampleTrack } from "@/components/library/pickerSampleTracks";
import { ListeningTimeAccumulator } from "./listeningTimeAccumulator";

const A = buildPickerSampleTrack("a", "A");
const B = buildPickerSampleTrack("b", "B");
const START = new Date(2026, 11, 11, 10, 0, 0).getTime();

describe("ListeningTimeAccumulator", () => {
  it("counts wall clock time and writes when playback pauses", () => {
    const accumulator = new ListeningTimeAccumulator();

    expect(accumulator.observe(A, START)).toBeNull();
    expect(accumulator.observe(A, START + 2000)).toBeNull();
    const record = accumulator.observe(null, START + 3000);

    expect(record).toMatchObject({ mediaId: "a", day: "2026-12-11", listenedMs: 3000 });
    expect(accumulator.observe(null, START + 4000)).toBeNull();
    expect(accumulator.flush()).toBeNull();
  });

  it("drops long gaps and credits the last stretch to the previous track", () => {
    const accumulator = new ListeningTimeAccumulator();
    accumulator.observe(A, START);
    expect(accumulator.observe(A, START + 60_000)).toBeNull();
    expect(accumulator.flush()).toBeNull();
    accumulator.observe(A, START + 61_000);

    const record = accumulator.observe(B, START + 62_000);

    expect(record).toMatchObject({ mediaId: "a", listenedMs: 2000 });
    expect(accumulator.flush()).toBeNull();
  });

  it("writes every fifteen seconds and splits at midnight", () => {
    const accumulator = new ListeningTimeAccumulator();
    const writes = Array.from({ length: 16 }, (_, second) =>
      accumulator.observe(A, START + second * 1000),
    ).filter(Boolean);
    expect(writes.map((record) => record!.listenedMs)).toEqual([15_000]);

    const midnight = new Date(2026, 11, 12, 0, 0, 0).getTime();
    const other = new ListeningTimeAccumulator();
    other.observe(A, midnight - 1000);
    expect(other.observe(A, midnight + 1000)).toMatchObject({ day: "2026-12-11", listenedMs: 2000 });
  });
});
