import type { LibraryMediaItem } from "./mediaCategorization";

export interface MediaSourceDuplicateInfo {
  sourceKey: string;
  sizeBytes: number;
}

export interface TrackedSourceDuplicate extends MediaSourceDuplicateInfo {
  item: LibraryMediaItem;
}

export interface AudioDuplicateGroup {
  sourceKey: string;
  /** A cópia sugerida para ficar vem primeiro. */
  tracks: readonly TrackedSourceDuplicate[];
}

export interface DuplicateRemoval {
  keptId: string;
  duplicate: LibraryMediaItem;
}

// Fica a mais antiga; no empate, a que tem capa e, por fim, o menor id.
function compareKeepPriority(
  a: TrackedSourceDuplicate,
  b: TrackedSourceDuplicate,
): number {
  return (
    a.item.createdAtEpochMs - b.item.createdAtEpochMs ||
    Number(a.item.coverArtPath === null) - Number(b.item.coverArtPath === null) ||
    a.item.id.localeCompare(b.item.id)
  );
}

export function groupDuplicateAudio(
  tracks: readonly TrackedSourceDuplicate[],
): AudioDuplicateGroup[] {
  const bySourceKey = new Map<string, TrackedSourceDuplicate[]>();
  for (const track of tracks) {
    bySourceKey.set(track.sourceKey, [
      ...(bySourceKey.get(track.sourceKey) ?? []),
      track,
    ]);
  }
  return [...bySourceKey]
    .filter(([, group]) => group.length > 1)
    .map(([sourceKey, group]) => ({
      sourceKey,
      tracks: [...group].sort(compareKeepPriority),
    }));
}

/** `keptBySourceKey` troca a sugestão pela escolha do usuário. */
export function planDuplicateRemovals(
  groups: readonly AudioDuplicateGroup[],
  keptBySourceKey: Readonly<Record<string, string>>,
): DuplicateRemoval[] {
  return groups.flatMap((group) => {
    const chosen = group.tracks.find(
      (track) => track.item.id === keptBySourceKey[group.sourceKey],
    );
    const kept = chosen ?? group.tracks[0];
    return group.tracks
      .filter((track) => kept && track.item.id !== kept.item.id)
      .map((track) => ({ keptId: kept!.item.id, duplicate: track.item }));
  });
}

export function reclaimableBytes(
  groups: readonly AudioDuplicateGroup[],
  keptBySourceKey: Readonly<Record<string, string>>,
): number {
  const removed = new Set(
    planDuplicateRemovals(groups, keptBySourceKey).map((r) => r.duplicate.id),
  );
  return groups
    .flatMap((group) => group.tracks)
    .filter((track) => removed.has(track.item.id))
    .reduce((total, track) => total + track.sizeBytes, 0);
}
