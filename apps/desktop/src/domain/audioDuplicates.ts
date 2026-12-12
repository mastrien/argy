import type { LibraryMediaItem } from "./mediaCategorization";

export interface HashedAudio {
  audioHash: string;
  sizeBytes: number;
}

export interface HashedTrack extends HashedAudio {
  item: LibraryMediaItem;
}

export interface AudioDuplicateGroup {
  audioHash: string;
  /** A cópia sugerida para ficar vem primeiro. */
  tracks: readonly HashedTrack[];
}

export interface DuplicateRemoval {
  keptId: string;
  duplicate: LibraryMediaItem;
}

// Fica a mais antiga; no empate, a que tem capa e, por fim, o menor id.
function compareKeepPriority(a: HashedTrack, b: HashedTrack): number {
  return (
    a.item.createdAtEpochMs - b.item.createdAtEpochMs ||
    Number(a.item.coverArtPath === null) - Number(b.item.coverArtPath === null) ||
    a.item.id.localeCompare(b.item.id)
  );
}

export function groupDuplicateAudio(tracks: readonly HashedTrack[]): AudioDuplicateGroup[] {
  const byHash = new Map<string, HashedTrack[]>();
  for (const track of tracks) {
    byHash.set(track.audioHash, [...(byHash.get(track.audioHash) ?? []), track]);
  }
  return [...byHash]
    .filter(([, group]) => group.length > 1)
    .map(([audioHash, group]) => ({
      audioHash,
      tracks: [...group].sort(compareKeepPriority),
    }));
}

/** `keptByHash` troca a sugestão pela escolha do usuário. */
export function planDuplicateRemovals(
  groups: readonly AudioDuplicateGroup[],
  keptByHash: Readonly<Record<string, string>>,
): DuplicateRemoval[] {
  return groups.flatMap((group) => {
    const chosen = group.tracks.find((t) => t.item.id === keptByHash[group.audioHash]);
    const kept = chosen ?? group.tracks[0];
    return group.tracks
      .filter((track) => kept && track.item.id !== kept.item.id)
      .map((track) => ({ keptId: kept!.item.id, duplicate: track.item }));
  });
}

export function reclaimableBytes(
  groups: readonly AudioDuplicateGroup[],
  keptByHash: Readonly<Record<string, string>>,
): number {
  const removed = new Set(planDuplicateRemovals(groups, keptByHash).map((r) => r.duplicate.id));
  return groups
    .flatMap((group) => group.tracks)
    .filter((track) => removed.has(track.item.id))
    .reduce((total, track) => total + track.sizeBytes, 0);
}
