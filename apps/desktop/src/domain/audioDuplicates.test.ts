import { describe, expect, it } from "vitest";
import { buildPickerSampleTrack } from "@/components/library/pickerSampleTracks";
import {
  groupDuplicateAudio,
  type HashedTrack,
  planDuplicateRemovals,
  reclaimableBytes,
} from "./audioDuplicates";

const track = (
  id: string,
  audioHash: string,
  createdAtEpochMs: number,
  coverArtPath: string | null = null,
): HashedTrack => ({
  audioHash,
  sizeBytes: 100,
  item: { ...buildPickerSampleTrack(id, id), createdAtEpochMs, coverArtPath },
});

const TRACKS = [
  track("new", "x", 30),
  track("old", "x", 10),
  track("alone", "y", 1),
  track("b", "z", 5),
  track("a", "z", 5),
  track("covered", "z", 5, "c.jpg"),
];

describe("audioDuplicates", () => {
  it("groups equal audio and suggests the oldest, then the one with cover", () => {
    const groups = groupDuplicateAudio(TRACKS);

    expect(groups.map((group) => group.tracks.map((t) => t.item.id))).toEqual([
      ["old", "new"],
      ["covered", "a", "b"],
    ]);
  });

  it("plans removals around the chosen copy and sums what they free", () => {
    const groups = groupDuplicateAudio(TRACKS);
    const plan = planDuplicateRemovals(groups, { x: "new", z: "missing" });

    expect(plan.map((r) => [r.keptId, r.duplicate.id])).toEqual([
      ["new", "old"],
      ["covered", "a"],
      ["covered", "b"],
    ]);
    expect(reclaimableBytes(groups, {})).toBe(300);
  });
});
