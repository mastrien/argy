import { describe, expect, it } from "vitest";
import {
  buildSidecarBinaryFilename,
  parseRustHostTargetTriple,
  REQUIRED_SIDECAR_BINARIES,
} from "./sidecarTargetTriple";

describe("sidecarTargetTriple", () => {
  it("appends .exe for Windows target triples", () => {
    expect(buildSidecarBinaryFilename("yt-dlp", "x86_64-pc-windows-msvc")).toBe(
      "yt-dlp-x86_64-pc-windows-msvc.exe",
    );
    expect(buildSidecarBinaryFilename("ffmpeg", "aarch64-pc-windows-msvc")).toBe(
      "ffmpeg-aarch64-pc-windows-msvc.exe",
    );
  });

  it("omits .exe for non-Windows target triples", () => {
    expect(buildSidecarBinaryFilename("ffprobe", "x86_64-unknown-linux-gnu")).toBe(
      "ffprobe-x86_64-unknown-linux-gnu",
    );
    expect(buildSidecarBinaryFilename("yt-dlp", "aarch64-apple-darwin")).toBe(
      "yt-dlp-aarch64-apple-darwin",
    );
  });

  it("rejects blank target triples", () => {
    expect(() => buildSidecarBinaryFilename("yt-dlp", "   ")).toThrow(
      /cannot be blank/i,
    );
  });

  it("parses host triple from rustc -vV output", () => {
    const sample = [
      "rustc 1.100.1 (20ddd0171 2026-11-25)",
      "binary: rustc",
      "host: x86_64-pc-windows-msvc",
      "release: 1.100.1",
    ].join("\n");

    expect(parseRustHostTargetTriple(sample)).toBe("x86_64-pc-windows-msvc");
  });

  it("throws when rustc -vV output lacks a host line", () => {
    expect(() => parseRustHostTargetTriple("rustc 1.100.1")).toThrow(
      /host:/i,
    );
  });

  it("lists yt-dlp, ffmpeg, and ffprobe as required sidecars", () => {
    expect(REQUIRED_SIDECAR_BINARIES).toEqual(["yt-dlp", "ffmpeg", "ffprobe"]);
  });
});
