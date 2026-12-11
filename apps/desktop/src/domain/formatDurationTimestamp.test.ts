import { describe, expect, it } from "vitest";
import {
  DESKTOP_NAVIGATION_ITEMS,
  detectUrlSourceKind,
  formatDurationTimestamp,
} from "./formatDurationTimestamp";

describe("formatDurationTimestamp", () => {
  it("normalizes non-positive and non-finite inputs to 00:00", () => {
    expect(formatDurationTimestamp(0)).toBe("00:00");
    expect(formatDurationTimestamp(-15)).toBe("00:00");
    expect(formatDurationTimestamp(Number.NaN)).toBe("00:00");
    expect(formatDurationTimestamp(Number.POSITIVE_INFINITY)).toBe("00:00");
  });

  it("formats sub-hour durations as MM:SS and hour-plus as H:MM:SS", () => {
    expect(formatDurationTimestamp(59.9)).toBe("00:59");
    expect(formatDurationTimestamp(125)).toBe("02:05");
    expect(formatDurationTimestamp(1201)).toBe("20:01");
    expect(formatDurationTimestamp(3661)).toBe("1:01:01");
  });
});

describe("detectUrlSourceKind", () => {
  it("returns empty for blank input", () => {
    expect(detectUrlSourceKind("   ")).toBe("empty");
  });

  it("recognizes YouTube watch, short, and playlist URLs", () => {
    expect(
      detectUrlSourceKind("https://www.youtube.com/watch?v=dQw4w9WgXcQ"),
    ).toBe("youtube");
    expect(detectUrlSourceKind("https://youtu.be/dQw4w9WgXcQ")).toBe(
      "youtube",
    );
    expect(
      detectUrlSourceKind("https://music.youtube.com/playlist?list=PL123"),
    ).toBe("youtube");
  });

  it("recognizes Google Drive and Docs links", () => {
    expect(
      detectUrlSourceKind("https://drive.google.com/file/d/abc123/view"),
    ).toBe("google-drive");
    expect(
      detectUrlSourceKind("https://docs.google.com/uc?export=download&id=xyz"),
    ).toBe("google-drive");
  });

  it("rejects spoofed hostnames, non-http schemes, and invalid URLs", () => {
    expect(
      detectUrlSourceKind("https://youtube.com.evil.example/watch?v=1"),
    ).toBe("unsupported");
    expect(detectUrlSourceKind("https://evil-drive.google.com.example/a")).toBe(
      "unsupported",
    );
    expect(detectUrlSourceKind("javascript:alert(1)")).toBe("unsupported");
    expect(detectUrlSourceKind("not a valid url")).toBe("unsupported");
  });

  it("exposes the six desktop navigation sections", () => {
    expect(DESKTOP_NAVIGATION_ITEMS.map((item) => item.id)).toEqual([
      "music",
      "podcasts",
      "playlists",
      "downloads",
      "stats",
      "settings",
    ]);
  });
});
