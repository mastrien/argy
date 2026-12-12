import { beforeEach, describe, expect, it } from "vitest";
import { buildPickerSampleTrack } from "@/components/library/pickerSampleTracks";
import {
  computePlaybackCompletionRatio,
  type PlaybackInteractionEvent,
} from "./playbackInteraction";
import { PlaybackInteractionRecorder } from "./playbackInteractionRecorder";
import {
  createEmptyPlaybackQueueState,
  type PlaybackQueueState,
  startPlaybackQueue,
} from "./playbackQueueEngine";

const A = { ...buildPickerSampleTrack("a", "a"), durationSeconds: 100 };
const B = { ...buildPickerSampleTrack("b", "b"), durationSeconds: 100 };
const queueAt = (id: string): PlaybackQueueState =>
  startPlaybackQueue({
    tracks: [A, B],
    startTrackId: id,
    activePlaylistId: "pl",
    activePlaylistName: "Treino",
  });
const EMPTY = createEmptyPlaybackQueueState();
const moment = (id: "a" | "b", positionSeconds: number) => ({
  track: id === "a" ? A : B,
  positionSeconds,
  queue: queueAt(id),
});

let now = 0;
let events: PlaybackInteractionEvent[] = [];
let recorder: PlaybackInteractionRecorder;
const types = () => events.map((event) => event.eventType);

function listenTo(seconds: number) {
  recorder.observe(A);
  for (let second = 0; second < seconds; second += 1) {
    now += 1000;
    recorder.observe(A);
  }
}

const startA = () =>
  recorder.selected({ track: undefined, positionSeconds: 0, queue: EMPTY }, queueAt("a"));

beforeEach(() => {
  now = new Date(2026, 11, 13, 21).getTime();
  events = [];
  recorder = new PlaybackInteractionRecorder(
    (event) => events.push(event),
    () => now,
  );
});

describe("PlaybackInteractionRecorder", () => {
  it("closes the previous track with what was heard when another is chosen", () => {
    startA();
    listenTo(25);

    recorder.selected(moment("a", 25), queueAt("b"));

    expect(types()).toEqual(["user_started", "switched_track", "user_started"]);
    expect(events[1]).toMatchObject({
      mediaId: "a",
      listenedMs: 25_000,
      completionRatio: 0.25,
      playlistName: "Treino",
      localWeekday: 7,
      localHour: 21,
    });
    expect(events[2]).toMatchObject({ mediaId: "b", previousMediaId: "a", listenedMs: 0 });
  });

  it("records skips without a start event for the next track", () => {
    startA();
    recorder.stepped("next", moment("a", 10), queueAt("b"));
    recorder.stepped("previous", moment("b", 5), queueAt("a"));

    expect(types()).toEqual(["user_started", "skipped_next", "skipped_previous"]);
    expect(events[2]).toMatchObject({ mediaId: "b", previousMediaId: "a" });
  });

  it("records a completion once and starts the next one automatically", () => {
    startA();
    recorder.finished(moment("a", 100), queueAt("b"));
    recorder.finished(moment("b", 100), null);
    recorder.finished(moment("b", 100), null);
    recorder.selected(moment("b", 100), queueAt("a"));

    expect(types()).toEqual([
      "user_started",
      "completed",
      "auto_advanced",
      "completed",
      "user_started",
    ]);
    expect(events[1]?.completionRatio).toBe(1);
  });

  it("opens a new session when a finished track is played again", () => {
    startA();
    recorder.finished(moment("a", 100), null);
    recorder.resumed(A);
    recorder.stepped("next", moment("a", 40), queueAt("b"));

    expect(types()).toEqual(["user_started", "completed", "skipped_next"]);
  });

  it("records queueing and removal of current and other tracks", () => {
    recorder.queued(A, "next", queueAt("a"), true);
    recorder.queued(B, "end", queueAt("a"), false);
    recorder.removed(B, moment("a", 30), queueAt("a"));
    recorder.removed(A, moment("a", 30), queueAt("b"));
    recorder.removed(A, { track: B, positionSeconds: 0, queue: EMPTY }, EMPTY);

    expect(types()).toEqual([
      "queued_play_next",
      "queued_end",
      "removed_from_queue",
      "removed_from_queue",
    ]);
    expect(events[2]).toMatchObject({ mediaId: "b", positionSeconds: 0 });
    expect(events[3]).toMatchObject({ mediaId: "a", positionSeconds: 30 });
  });

  it("measures completion inside the playback window", () => {
    const trimmed = { durationSeconds: 100, playbackStartSeconds: 20, playbackEndSeconds: 60 };

    expect(computePlaybackCompletionRatio(trimmed, 10)).toBe(0);
    expect(computePlaybackCompletionRatio(trimmed, 40)).toBe(0.5);
    expect(computePlaybackCompletionRatio(trimmed, 90)).toBe(1);
    expect(computePlaybackCompletionRatio({ durationSeconds: 0 }, 5)).toBe(0);
  });

  it("never reports a finished track as its own predecessor when removed", () => {
    startA();
    recorder.stepped("next", moment("a", 10), queueAt("b"));
    recorder.finished(moment("b", 100), null);
    recorder.removed(B, moment("b", 100), queueAt("a"));

    expect(events.at(-1)).toMatchObject({ mediaId: "b", previousMediaId: "a" });

    startA();
    recorder.finished(moment("a", 100), null);
    recorder.removed(A, moment("a", 100), EMPTY);

    expect(events.at(-1)?.eventType).toBe("removed_from_queue");
    expect(events.at(-1)?.previousMediaId).not.toBe("a");
  });

  it("links queued and ended tracks to what was playing", () => {
    startA();
    recorder.queued(B, "next", queueAt("a"), false);
    recorder.removed(A, moment("a", 30), queueAt("b"));
    recorder.stepped("next", moment("b", 5), queueAt("a"));

    expect(events[1]).toMatchObject({ eventType: "queued_play_next", previousMediaId: "a" });
    expect(events[3]).toMatchObject({ eventType: "skipped_next", previousMediaId: "a" });
  });

  it("never links a restarted track to itself when it ends", () => {
    startA();
    recorder.stepped("next", moment("a", 10), queueAt("a"));
    recorder.finished(moment("a", 100), null);

    expect(events.at(-1)).toMatchObject({ eventType: "completed", previousMediaId: null });
  });
});
