export type UrlSourceKind = "youtube" | "google-drive" | "empty" | "unsupported";

export type DesktopNavigationSection =
  | "music"
  | "podcasts"
  | "playlists"
  | "downloads"
  | "stats"
  | "settings";

export interface DesktopNavigationItem {
  id: DesktopNavigationSection;
  label: string;
  description: string;
}

export const DESKTOP_NAVIGATION_ITEMS: readonly DesktopNavigationItem[] = [
  {
    id: "music",
    label: "Músicas",
    description: "Faixas curtas e biblioteca musical local",
  },
  {
    id: "podcasts",
    label: "Podcasts",
    description: "Episódios longos com retomada e velocidade",
  },
  {
    id: "playlists",
    label: "Playlists",
    description: "Coleções organizadas e fila de reprodução",
  },
  {
    id: "downloads",
    label: "Downloads",
    description: "Fila transparente, vídeos temporários e histórico",
  },
  {
    id: "stats",
    label: "Estatísticas",
    description: "Tempo ouvido por período, origem e faixa",
  },
  {
    id: "settings",
    label: "Configurações",
    description: "Pasta de saída, formato de áudio e atualizações",
  },
];

export function formatDurationTimestamp(totalSeconds: number): string {
  if (!Number.isFinite(totalSeconds) || totalSeconds <= 0) {
    return "00:00";
  }

  const wholeSeconds = Math.floor(totalSeconds);
  const hours = Math.floor(wholeSeconds / 3600);
  const minutes = Math.floor((wholeSeconds % 3600) / 60);
  const seconds = wholeSeconds % 60;

  const paddedMinutes = String(minutes).padStart(2, "0");
  const paddedSeconds = String(seconds).padStart(2, "0");

  if (hours > 0) {
    return `${hours}:${paddedMinutes}:${paddedSeconds}`;
  }
  return `${paddedMinutes}:${paddedSeconds}`;
}

export function detectUrlSourceKind(rawUrl: string): UrlSourceKind {
  const trimmed = rawUrl.trim();
  if (trimmed.length === 0) {
    return "empty";
  }

  let parsed: URL;
  try {
    parsed = new URL(trimmed);
  } catch {
    return "unsupported";
  }

  if (parsed.protocol !== "http:" && parsed.protocol !== "https:") {
    return "unsupported";
  }

  const hostname = parsed.hostname.toLowerCase();
  if (hostname === "youtu.be" || /(^|\.)youtube\.com$/.test(hostname)) {
    return "youtube";
  }
  if (hostname === "drive.google.com" || hostname === "docs.google.com") {
    return "google-drive";
  }

  return "unsupported";
}
