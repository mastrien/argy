import { describe, expect, it } from "vitest";
import { buildPickerSampleTrack } from "@/components/library/pickerSampleTracks";
import { hasLocalAudio } from "./localAudio";
import {
  createEmptyPlaybackQueueState,
  enqueueTrackNextOrEnd,
  startPlaybackQueue,
} from "./playbackQueueEngine";

const local = buildPickerSampleTrack("a", "Aqui");
const remote = { ...buildPickerSampleTrack("b", "Lá"), filePath: "" };

describe("entradas sem áudio", () => {
  it("são reconhecidas pelo caminho vazio", () => {
    expect(hasLocalAudio(local)).toBe(true);
    expect(hasLocalAudio(remote)).toBe(false);
    expect(hasLocalAudio({ filePath: "  " })).toBe(false);
  });

  it("nunca entram na fila de reprodução", () => {
    const queue = startPlaybackQueue({ tracks: [remote, local], startTrackId: "a" });
    expect(queue.tracks.map((track) => track.id)).toEqual(["a"]);

    expect(enqueueTrackNextOrEnd(queue, remote, "next")).toBe(queue);
    expect(enqueueTrackNextOrEnd(queue, remote, "end")).toBe(queue);
    const empty = createEmptyPlaybackQueueState();
    expect(enqueueTrackNextOrEnd(empty, remote, "end")).toBe(empty);
    expect(startPlaybackQueue({ tracks: [remote] }).tracks).toEqual([]);
  });
});
