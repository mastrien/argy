// Downloads real Windows sidecar binaries (yt-dlp, ffmpeg, ffprobe) for desktop bundling.
import { execFileSync } from "node:child_process";
import { copyFileSync, createWriteStream, existsSync, mkdirSync, rmSync } from "node:fs";
import { homedir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { Readable } from "node:stream";
import { pipeline } from "node:stream/promises";
import { fileURLToPath } from "node:url";

const scriptDir = dirname(fileURLToPath(import.meta.url));
const binariesDir = resolve(scriptDir, "../src-tauri/binaries");
const YTDLP_WIN_URL = "https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp.exe";
const FFMPEG_WIN_ZIP_URL =
  "https://github.com/BtbN/FFmpeg-Builds/releases/download/latest/ffmpeg-master-latest-win64-gpl.zip";

function resolveRustHostTriple() {
  const rustc = join(homedir(), ".cargo", "bin", process.platform === "win32" ? "rustc.exe" : "rustc");
  const output = execFileSync(existsSync(rustc) ? rustc : "rustc", ["-vV"], { encoding: "utf8" });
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

async function main() {
  if (process.platform !== "win32") {
    throw new Error("sidecars:fetch currently targets Windows x64 binaries.");
  }
  const triple = resolveRustHostTriple();
  mkdirSync(binariesDir, { recursive: true });

  const ytDlpTarget = join(binariesDir, `yt-dlp-${triple}.exe`);
  console.log(`Downloading yt-dlp -> ${ytDlpTarget}`);
  await downloadFile(YTDLP_WIN_URL, ytDlpTarget);

  const tempExtractDir = join(binariesDir, ".ffmpeg-tmp");
  const zipPath = join(tempExtractDir, "ffmpeg.zip");
  rmSync(tempExtractDir, { recursive: true, force: true });
  mkdirSync(tempExtractDir, { recursive: true });

  console.log("Downloading FFmpeg + FFprobe release zip...");
  await downloadFile(FFMPEG_WIN_ZIP_URL, zipPath);
  execFileSync(
    "powershell",
    ["-NoProfile", "-Command", `Expand-Archive -Path '${zipPath}' -DestinationPath '${tempExtractDir}' -Force`],
    { stdio: "inherit" },
  );

  const found = execFileSync(
    "powershell",
    [
      "-NoProfile",
      "-Command",
      `Get-ChildItem -Path '${tempExtractDir}' -Recurse -Include ffmpeg.exe,ffprobe.exe | Select-Object -ExpandProperty FullName`,
    ],
    { encoding: "utf8" },
  )
    .split(/\r?\n/)
    .map((line) => line.trim())
    .filter(Boolean);

  for (const name of ["ffmpeg", "ffprobe"]) {
    const src = found.find((p) => p.toLowerCase().endsWith(`${name}.exe`));
    if (!src) {
      throw new Error(`${name}.exe not found inside FFmpeg archive.`);
    }
    copyFileSync(src, join(binariesDir, `${name}-${triple}.exe`));
  }

  rmSync(tempExtractDir, { recursive: true, force: true });
  console.log("Sidecars provisioned successfully.");
}

await main();
