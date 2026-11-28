export interface DesktopUpdateInfo {
  currentVersion: string;
  availableVersion: string;
  releaseNotes: string | null;
  publishedAt: string | null;
}

export type DesktopUpdatePhase =
  | "idle"
  | "checking"
  | "available"
  | "downloading"
  | "installing"
  | "ready-to-restart"
  | "up-to-date"
  | "error";

export interface DesktopUpdateState {
  phase: DesktopUpdatePhase;
  updateInfo: DesktopUpdateInfo | null;
  downloadedBytes: number;
  totalBytes: number | null;
  errorMessage: string | null;
  isDismissed: boolean;
  checkSource: "startup" | "manual" | null;
}

export function createInitialDesktopUpdateState(): DesktopUpdateState {
  return {
    phase: "idle",
    updateInfo: null,
    downloadedBytes: 0,
    totalBytes: null,
    errorMessage: null,
    isDismissed: false,
    checkSource: null,
  };
}

export function computeUpdateProgressPercent(
  downloadedBytes: number,
  totalBytes: number | null,
): number {
  if (
    totalBytes === null ||
    !Number.isFinite(totalBytes) ||
    totalBytes <= 0 ||
    !Number.isFinite(downloadedBytes) ||
    downloadedBytes <= 0
  ) {
    return 0;
  }
  const ratio = (downloadedBytes / totalBytes) * 100;
  return Math.max(0, Math.min(100, Math.round(ratio)));
}

function parseSemverParts(raw: string): number[] | null {
  const cleaned = raw.trim().replace(/^v/i, "").split("-")[0] ?? "";
  if (!cleaned) {
    return null;
  }
  const segments = cleaned.split(".");
  const parsed: number[] = [];
  for (const segment of segments) {
    if (!/^\d+$/.test(segment)) {
      return null;
    }
    parsed.push(Number(segment));
  }
  return parsed;
}

export function isNewerSemanticVersion(
  current: string,
  candidate: string,
): boolean {
  const currentParts = parseSemverParts(current);
  const candidateParts = parseSemverParts(candidate);
  if (!currentParts || !candidateParts) {
    return false;
  }
  const maxLen = Math.max(currentParts.length, candidateParts.length);
  for (let index = 0; index < maxLen; index += 1) {
    const a = currentParts[index] ?? 0;
    const b = candidateParts[index] ?? 0;
    if (b > a) {
      return true;
    }
    if (b < a) {
      return false;
    }
  }
  return false;
}
