import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { describe, expect, it } from "vitest";
import { findExecutablesRecursively } from "../../scripts/fetchRealSidecars.mjs";

describe("fetchRealSidecars.findExecutablesRecursively", () => {
  it("locates nested executables case-insensitively without invoking PowerShell", () => {
    const tempRoot = mkdtempSync(join(tmpdir(), "argy-sidecar-search-"));
    try {
      const nestedBinDir = join(tempRoot, "ffmpeg-master-win64-gpl", "bin");
      mkdirSync(nestedBinDir, { recursive: true });
      const ffmpegPath = join(nestedBinDir, "FFMPEG.EXE");
      const ffprobePath = join(nestedBinDir, "ffprobe.exe");
      writeFileSync(ffmpegPath, "fake-ffmpeg");
      writeFileSync(ffprobePath, "fake-ffprobe");
      writeFileSync(join(tempRoot, "README.txt"), "ignore");

      const matched = findExecutablesRecursively(tempRoot, [
        "ffmpeg.exe",
        "ffprobe.exe",
      ]);

      expect(matched.get("ffmpeg.exe")).toBe(ffmpegPath);
      expect(matched.get("ffprobe.exe")).toBe(ffprobePath);
      expect(matched.size).toBe(2);
    } finally {
      rmSync(tempRoot, { recursive: true, force: true });
    }
  });
});
