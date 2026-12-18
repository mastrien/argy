import type { MediaSourceProvider } from "./mediaCategorization";

const SOURCE_ID_PATTERN = /^[A-Za-z0-9_-]{1,64}$/;

function parseHttpUrl(rawUrl: string): URL | null {
  try {
    const parsed = new URL(rawUrl.trim());
    if (parsed.protocol !== "http:" && parsed.protocol !== "https:") {
      return null;
    }
    return parsed;
  } catch {
    return null;
  }
}

export function extractYoutubeVideoId(rawUrl: string): string | null {
  const parsed = parseHttpUrl(rawUrl);
  if (!parsed) {
    return null;
  }
  const host = parsed.hostname.toLowerCase();
  const segments = parsed.pathname.split("/").filter(Boolean);
  let candidate: string | null = null;
  if (host === "youtu.be") {
    candidate = segments[0] ?? null;
  } else if (host === "youtube.com" || host.endsWith(".youtube.com")) {
    const queryVideo = parsed.searchParams.get("v")?.trim();
    if (queryVideo) {
      candidate = queryVideo;
    } else if (
      segments.length >= 2 &&
      (segments[0] === "shorts" ||
        segments[0] === "embed" ||
        segments[0] === "live" ||
        segments[0] === "v")
    ) {
      candidate = segments[1] ?? null;
    }
  }
  const trimmed = candidate?.trim() ?? "";
  return SOURCE_ID_PATTERN.test(trimmed) ? trimmed : null;
}

export function extractGoogleDriveFileId(rawUrl: string): string | null {
  const parsed = parseHttpUrl(rawUrl);
  if (!parsed) {
    return null;
  }
  const host = parsed.hostname.toLowerCase();
  if (host !== "drive.google.com" && host !== "docs.google.com") {
    return null;
  }
  const segments = parsed.pathname.split("/").filter(Boolean);
  const marker = segments.indexOf("d");
  const candidate =
    marker !== -1 && marker + 1 < segments.length
      ? segments[marker + 1]
      : parsed.searchParams.get("id");
  const trimmed = candidate?.trim() ?? "";
  return SOURCE_ID_PATTERN.test(trimmed) ? trimmed : null;
}

export function canonicalMediaSourceKey(
  provider: MediaSourceProvider,
  rawUrl: string,
): string | null {
  if (provider === "youtube") {
    const videoId = extractYoutubeVideoId(rawUrl);
    return videoId ? `youtube:${videoId}` : null;
  }
  const fileId = extractGoogleDriveFileId(rawUrl);
  return fileId ? `google_drive:${fileId}` : null;
}
