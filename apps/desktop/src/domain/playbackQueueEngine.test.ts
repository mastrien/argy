import { describe, expect, it } from "vitest";
import type { LibraryMediaItem } from "@/domain/mediaCategorization";
import {
  canStepBackwardInQueue,
  canStepForwardInQueue,
  computeSkippedPositionSeconds,
  createEmptyPlaybackQueueState,
  enqueueTrackNextOrEnd,
  getCurrentQueuedTrack,
  getOrderedQueueTracks,
  removeTrackFromPlaybackQueue,
  resolveInitialResumeSeconds,
  selectQueuedTrackById,
  startPlaybackQueue,
  stepPlaybackQueue,
  togglePlaybackShuffle,
  updateTrackInPlaybackQueue,
} from "./playbackQueueEngine";
import { buildPickerSampleTrack } from "@/components/library/pickerSampleTracks";

function makeTrack(
  id: string,
  overrides: Partial<LibraryMediaItem> = {},
): LibraryMediaItem {
  return {
    id,
    title: `Faixa ${id}`,
    author: "Artista Argy",
    sourceUrl: `https://youtu.be/${id}`,
    sourceProvider: "youtube",
    durationSeconds: 200,
    category: "music",
    isCategoryManual: false,
    audioFormat: "mp3",
    bitrateKbps: 320,
    filePath: `C:/Argy/${id}.mp3`,
    coverArtPath: null,
    lastPositionSeconds: 0,
    createdAtEpochMs: 100,
    ...overrides,
  };
}

describe("playbackQueueEngine", () => {
  it("resumes podcasts from saved position and restarts music or finished podcasts at zero", () => {
    const podcastInProgress = makeTrack("p1", {
      category: "podcast",
      durationSeconds: 2400,
      lastPositionSeconds: 830,
    });
    const finishedPodcast = makeTrack("p2", {
      category: "podcast",
      durationSeconds: 1800,
      lastPositionSeconds: 1800,
    });
    const musicTrack = makeTrack("m1", {
      category: "music",
      durationSeconds: 210,
      lastPositionSeconds: 95,
    });

    expect(resolveInitialResumeSeconds(podcastInProgress)).toBe(830);
    expect(resolveInitialResumeSeconds(finishedPodcast)).toBe(0);
    expect(resolveInitialResumeSeconds(musicTrack)).toBe(0);
  });

  it("clamps +/-15s and +/-30s skip calculations within [0, durationSeconds]", () => {
    expect(computeSkippedPositionSeconds(10, -30, 1800)).toBe(0);
    expect(computeSkippedPositionSeconds(45, -15, 1800)).toBe(30);
    expect(computeSkippedPositionSeconds(45, 15, 1800)).toBe(60);
    expect(computeSkippedPositionSeconds(1785, 30, 1800)).toBe(1800);
  });

  it("pins selected track first when starting queue with shuffle and preserves current track when toggling", () => {
    const tracks = [makeTrack("m1"), makeTrack("m2"), makeTrack("m3"), makeTrack("m4")];
    const shuffled = startPlaybackQueue({
      tracks,
      startTrackId: "m2",
      shuffleEnabled: true,
      activePlaylistId: "pl-1",
      activePlaylistName: "Foco",
      randomSource: () => 0.1,
    });

    expect(getCurrentQueuedTrack(shuffled)?.id).toBe("m2");
    expect(shuffled.shuffleEnabled).toBe(true);
    expect(getOrderedQueueTracks(shuffled).map((t) => t.id)).toHaveLength(4);

    const restored = togglePlaybackShuffle(shuffled, false);
    expect(restored.shuffleEnabled).toBe(false);
    expect(getCurrentQueuedTrack(restored)?.id).toBe("m2");
    expect(getOrderedQueueTracks(restored).map((t) => t.id)).toEqual([
      "m1",
      "m2",
      "m3",
      "m4",
    ]);
  });

  it("enqueues tracks next or at end, steps backward/forward, selects by id, and removes safely", () => {
    const m1 = makeTrack("m1");
    const m2 = makeTrack("m2");
    const m3 = makeTrack("m3");
    let queue = createEmptyPlaybackQueueState();

    queue = enqueueTrackNextOrEnd(queue, m1, "end");
    queue = enqueueTrackNextOrEnd(queue, m2, "end");
    queue = enqueueTrackNextOrEnd(queue, m3, "next");

    expect(getOrderedQueueTracks(queue).map((t) => t.id)).toEqual(["m1", "m3", "m2"]);
    expect(canStepBackwardInQueue(queue)).toBe(false);
    expect(canStepForwardInQueue(queue)).toBe(true);

    queue = stepPlaybackQueue(queue, "next");
    expect(getCurrentQueuedTrack(queue)?.id).toBe("m3");
    expect(canStepBackwardInQueue(queue)).toBe(true);

    queue = selectQueuedTrackById(queue, "m2");
    expect(getCurrentQueuedTrack(queue)?.id).toBe("m2");

    queue = updateTrackInPlaybackQueue(queue, { ...m2, lastPositionSeconds: 42 });
    expect(getCurrentQueuedTrack(queue)?.lastPositionSeconds).toBe(42);

    queue = removeTrackFromPlaybackQueue(queue, "m2");
    expect(getCurrentQueuedTrack(queue)?.id).toBe("m3");
  });

  it.each([
    ["m1", ["m2", "m1", "m3", "m4"]],
    ["m4", ["m1", "m2", "m4", "m3"]],
  ])("moves the queued track %s right after the current one", (movedId, expected) => {
    const tracks = ["m1", "m2", "m3", "m4"].map((id) => buildPickerSampleTrack(id, id));
    const queue = startPlaybackQueue({ tracks, startTrackId: "m2" });
    const moved = tracks.find((track) => track.id === movedId)!;

    const next = enqueueTrackNextOrEnd(queue, moved, "next");

    expect(getOrderedQueueTracks(next).map((track) => track.id)).toEqual(expected);
    expect(getCurrentQueuedTrack(next)?.id).toBe("m2");
  });

  it.each([
    ["music", 0, 30],
    ["podcast", 0, 30],
    ["podcast", 10, 30],
    ["podcast", 90, 90],
    ["podcast", 150, 30],
    ["podcast", 190, 30],
  ] as const)("resumes a trimmed %s saved at %i from %i", (category, saved, expected) => {
    const track = makeTrack("t", {
      category,
      lastPositionSeconds: saved,
      playbackStartSeconds: 30,
      playbackEndSeconds: 150,
    });

    expect(resolveInitialResumeSeconds(track)).toBe(expected);
  });
});
