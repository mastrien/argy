// tauri-build verifies externalBin files at compile time even when real
// sidecar executables are excluded from git via .gitignore.
import { execFileSync } from "node:child_process";
import { existsSync, mkdirSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const scriptDir = dirname(fileURLToPath(import.meta.url));
const binariesDir = resolve(scriptDir, "../src-tauri/binaries");
const SIDECARS = ["yt-dlp", "ffmpeg", "ffprobe"];

function resolveRustHostTriple() {
  const candidates = [
    "rustc",
    join(homedir(), ".cargo", "bin", process.platform === "win32" ? "rustc.exe" : "rustc"),
  ];

  for (const rustcBin of candidates) {
    try {
      const output = execFileSync(rustcBin, ["-vV"], { encoding: "utf8" });
      const match = /^host:\s+(\S+)\s*$/m.exec(output);
      if (match?.[1]) {
        return match[1];
      }
    } catch {
      // Try next rustc location before falling back to platform default.
    }
  }

  if (process.platform === "win32") {
    return process.arch === "arm64"
      ? "aarch64-pc-windows-msvc"
      : "x86_64-pc-windows-msvc";
  }
  if (process.platform === "darwin") {
    return process.arch === "arm64"
      ? "aarch64-apple-darwin"
      : "x86_64-apple-darwin";
  }
  return process.arch === "arm64"
    ? "aarch64-unknown-linux-gnu"
    : "x86_64-unknown-linux-gnu";
}

function ensurePlaceholders() {
  const triple = resolveRustHostTriple();
  const suffix = triple.includes("windows") ? ".exe" : "";
  mkdirSync(binariesDir, { recursive: true });

  for (const binaryName of SIDECARS) {
    const filePath = join(binariesDir, `${binaryName}-${triple}${suffix}`);
    if (!existsSync(filePath)) {
      writeFileSync(filePath, `placeholder-sidecar:${binaryName}:${triple}\n`, "utf8");
    }
  }
}

ensurePlaceholders();
