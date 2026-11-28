export type SidecarBinaryName = "yt-dlp" | "ffmpeg" | "ffprobe";

export const REQUIRED_SIDECAR_BINARIES: readonly SidecarBinaryName[] = [
  "yt-dlp",
  "ffmpeg",
  "ffprobe",
];

export function buildSidecarBinaryFilename(
  binaryBaseName: SidecarBinaryName,
  rustTargetTriple: string,
): string {
  const normalizedTriple = rustTargetTriple.trim();
  if (normalizedTriple.length === 0) {
    throw new Error("Rust target triple cannot be blank.");
  }

  const suffix = normalizedTriple.includes("windows") ? ".exe" : "";
  return `${binaryBaseName}-${normalizedTriple}${suffix}`;
}

export function parseRustHostTargetTriple(
  rustcVerboseVersionOutput: string,
): string {
  const lines = rustcVerboseVersionOutput.split(/\r?\n/);
  for (const line of lines) {
    const match = /^host:\s+(\S+)\s*$/.exec(line);
    if (match?.[1]) {
      return match[1];
    }
  }

  throw new Error("Could not find 'host:' line in rustc -vV output.");
}
