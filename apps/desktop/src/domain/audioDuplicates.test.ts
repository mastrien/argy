import { describe, expect, it } from "vitest";
import { buildPickerSampleTrack } from "@/components/library/pickerSampleTracks";
import {
  groupDuplicateAudio,
  planDuplicateRemovals,
  reclaimableBytes,
  type TrackedSourceDuplicate,
} from "./audioDuplicates";

const track = (
  id: string,
  sourceKey: string,
  createdAtEpochMs: number,
  coverArtPath: string | null = null,
): TrackedSourceDuplicate => ({
  sourceKey,
  sizeBytes: 100,
  item: { ...buildPickerSampleTrack(id, id), createdAtEpochMs, coverArtPath },
});

const TRACKS = [
  track("new", "youtube:x", 30),
  track("old", "youtube:x", 10),
  track("alone", "youtube:y", 1),
  track("b", "google_drive:z", 5),
  track("a", "google_drive:z", 5),
  track("covered", "google_drive:z", 5, "c.jpg"),
];

describe("audioDuplicates", () => {
  it("groups tracks from the same canonical link and suggests oldest, then with cover", () => {
    const groups = groupDuplicateAudio(TRACKS);

    expect(groups.map((group) => group.tracks.map((t) => t.item.id))).toEqual([
      ["old", "new"],
      ["covered", "a", "b"],
    ]);
  });

  it("plans removals around the chosen copy and sums what they free", () => {
    const groups = groupDuplicateAudio(TRACKS);
    const plan = planDuplicateRemovals(groups, {
      "youtube:x": "new",
      "google_drive:z": "missing",
    });

    expect(plan.map((r) => [r.keptId, r.duplicate.id])).toEqual([
      ["new", "old"],
      ["covered", "a"],
      ["covered", "b"],
    ]);
    expect(reclaimableBytes(groups, {})).toBe(300);
  });
});
