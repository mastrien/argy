// Downloads real Windows sidecar binaries (yt-dlp, ffmpeg, ffprobe) for desktop bundling.
import { execFileSync } from "node:child_process";
import {
  copyFileSync,
  createWriteStream,
  existsSync,
  mkdirSync,
  readdirSync,
  rmSync,
  statSync,
} from "node:fs";
import { homedir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { Readable } from "node:stream";
import { pipeline } from "node:stream/promises";
import { fileURLToPath } from "node:url";

const scriptDir = dirname(fileURLToPath(import.meta.url));
const binariesDir = resolve(scriptDir, "../src-tauri/binaries");
const MIN_REAL_SIDECAR_BYTES = 100_000;
const YTDLP_WIN_URL =
  "https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp.exe";
const FFMPEG_WIN_ZIP_URL =
  "https://github.com/BtbN/FFmpeg-Builds/releases/download/latest/ffmpeg-master-latest-win64-gpl.zip";

export function findExecutablesRecursively(rootDir, targetNames) {
  const remaining = new Set(targetNames.map((name) => name.toLowerCase()));
  const matched = new Map();

  function walk(currentDir) {
    for (const entry of readdirSync(currentDir, { withFileTypes: true })) {
      const fullPath = join(currentDir, entry.name);
      if (entry.isDirectory()) {
        walk(fullPath);
        continue;
      }
      if (entry.isFile()) {
        const lowerName = entry.name.toLowerCase();
        if (remaining.has(lowerName) && !matched.has(lowerName)) {
          matched.set(lowerName, fullPath);
        }
      }
    }
  }

  walk(rootDir);
  return matched;
}

function resolveRustHostTriple() {
  const rustc = join(
    homedir(),
    ".cargo",
    "bin",
    process.platform === "win32" ? "rustc.exe" : "rustc",
  );
  const output = execFileSync(existsSync(rustc) ? rustc : "rustc", ["-vV"], {
    encoding: "utf8",
  });
  const match = /^host:\s+(\S+)\s*$/m.exec(output);
  if (!match?.[1]) {
    throw new Error("Could not detect rustc host target triple.");
  }
  return match[1];
}

async function downloadFile(url, destinationPath) {
  const response = await fetch(url, { redirect: "follow" });
  if (!response.ok || !response.body) {
    throw new Error(`HTTP ${response.status} downloading ${url}`);
  }
  const readable = Readable.fromWeb(response.body);
  await pipeline(readable, createWriteStream(destinationPath));
}

function assertValidBinarySize(filePath, label) {
  if (!existsSync(filePath) || statSync(filePath).size <= MIN_REAL_SIDECAR_BYTES) {
    throw new Error(`Provisioned ${label} binary appears invalid or too small: ${filePath}`);
  }
}

export async function main() {
  if (process.platform !== "win32") {
    throw new Error("sidecars:fetch currently targets Windows x64 binaries.");
  }
  const triple = resolveRustHostTriple();
  mkdirSync(binariesDir, { recursive: true });

  const ytDlpTarget = join(binariesDir, `yt-dlp-${triple}.exe`);
  console.log(`Downloading yt-dlp -> ${ytDlpTarget}`);
  await downloadFile(YTDLP_WIN_URL, ytDlpTarget);
  assertValidBinarySize(ytDlpTarget, "yt-dlp");

  const tempExtractDir = join(binariesDir, ".ffmpeg-tmp");
  const zipPath = join(tempExtractDir, "ffmpeg.zip");
  rmSync(tempExtractDir, { recursive: true, force: true });
  mkdirSync(tempExtractDir, { recursive: true });

  console.log("Downloading FFmpeg + FFprobe release zip...");
  await downloadFile(FFMPEG_WIN_ZIP_URL, zipPath);
  execFileSync("tar", ["-xf", zipPath, "-C", tempExtractDir], {
    stdio: "inherit",
  });

  const located = findExecutablesRecursively(tempExtractDir, [
    "ffmpeg.exe",
    "ffprobe.exe",
  ]);
  for (const name of ["ffmpeg", "ffprobe"]) {
    const src = located.get(`${name}.exe`);
    if (!src) {
      throw new Error(`${name}.exe not found inside FFmpeg archive.`);
    }
    const dest = join(binariesDir, `${name}-${triple}.exe`);
    copyFileSync(src, dest);
    assertValidBinarySize(dest, name);
  }

  rmSync(tempExtractDir, { recursive: true, force: true });
  console.log("Sidecars provisioned successfully.");
}

if (
  process.argv[1] &&
  resolve(process.argv[1]) === fileURLToPath(import.meta.url)
) {
  await main();
}
