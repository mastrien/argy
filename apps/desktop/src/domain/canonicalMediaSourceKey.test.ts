import { describe, expect, it } from "vitest";
import {
  canonicalMediaSourceKey,
  extractGoogleDriveFileId,
  extractYoutubeVideoId,
} from "./canonicalMediaSourceKey";

describe("canonicalMediaSourceKey", () => {
  it("normalizes YouTube video links across standalone, playlist, shorts, and music variants", () => {
    const variants = [
      "https://youtu.be/dQw4w9WgXcQ?si=token",
      "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
      "https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=PL123&index=2&t=30s",
      "https://music.youtube.com/watch?v=dQw4w9WgXcQ",
      "https://m.youtube.com/watch?v=dQw4w9WgXcQ",
      "https://www.youtube.com/shorts/dQw4w9WgXcQ",
      "https://www.youtube.com/embed/dQw4w9WgXcQ",
      "https://www.youtube.com/live/dQw4w9WgXcQ",
    ];
    for (const url of variants) {
      expect(canonicalMediaSourceKey("youtube", url)).toBe("youtube:dQw4w9WgXcQ");
    }
    expect(extractYoutubeVideoId("https://www.youtube.com/playlist?list=PL123")).toBeNull();
    expect(canonicalMediaSourceKey("youtube", "https://drive.google.com/file/d/abc/view")).toBeNull();
  });

  it("normalizes Google Drive file links across /file/d/, /open, and /uc shapes", () => {
    const variants = [
      "https://drive.google.com/file/d/abc_123-XYZ/view?usp=sharing",
      "https://drive.google.com/open?id=abc_123-XYZ",
      "https://drive.google.com/uc?id=abc_123-XYZ&export=download",
    ];
    for (const url of variants) {
      expect(canonicalMediaSourceKey("google-drive", url)).toBe("google_drive:abc_123-XYZ");
    }
    expect(extractGoogleDriveFileId("https://drive.google.com/drive/my-drive")).toBeNull();
    expect(extractGoogleDriveFileId("ftp://drive.google.com/open?id=abc")).toBeNull();
  });
});
