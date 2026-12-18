import { useEffect, useRef, useState } from "react";
import { describeDesktopCommandError } from "@/domain/describeDesktopCommandError";
import {
  type AudioDuplicateGroup,
  groupDuplicateAudio,
  planDuplicateRemovals,
  type TrackedSourceDuplicate,
} from "@/domain/audioDuplicates";
import type { LibraryMediaItem } from "@/domain/mediaCategorization";
import type { AudioDeduplicationPort } from "@/services/audioDeduplicationPort";

export type DeduplicationState =
  | { phase: "idle"; errorMessage?: string }
  | { phase: "scanning" | "removing"; done: number; total: number }
  | { phase: "review"; groups: readonly AudioDuplicateGroup[]; unreadableCount: number }
  | { phase: "done"; removedCount: number; freedBytes: number; failures: readonly string[] };

export interface UseAudioDeduplicationOptions {
  port: AudioDeduplicationPort;
  items: readonly LibraryMediaItem[];
  onLibraryChanged: () => void;
  initialState?: DeduplicationState;
}

export function useAudioDeduplication({
  port,
  items,
  onLibraryChanged,
  initialState = { phase: "idle" },
}: UseAudioDeduplicationOptions) {
  const [state, setState] = useState<DeduplicationState>(initialState);
  const [keptBySourceKey, setKeptBySourceKey] = useState<Record<string, string>>({});
  const isCancelledRef = useRef(false);
  // Sair da tela interrompe o trabalho entre uma faixa e outra.
  useEffect(() => {
    isCancelledRef.current = false;
    return () => {
      isCancelledRef.current = true;
    };
  }, []);

  async function scan() {
    isCancelledRef.current = false;
    setKeptBySourceKey({});
    const tracks: TrackedSourceDuplicate[] = [];
    let unreadableCount = 0;
    try {
      for (const [index, item] of items.entries()) {
        if (isCancelledRef.current) {
          return setState({ phase: "idle" });
        }
        setState({ phase: "scanning", done: index, total: items.length });
        const info = await port.resolveSourceInfo(item.id);
        if (info) {
          tracks.push({ ...info, item });
        } else {
          unreadableCount += 1;
        }
      }
      setState({ phase: "review", groups: groupDuplicateAudio(tracks), unreadableCount });
    } catch (error) {
      const errorMessage = describeDesktopCommandError(error, "Falha ao verificar.");
      setState({ phase: "idle", errorMessage });
    }
  }

  async function removeDuplicates() {
    if (state.phase !== "review") {
      return;
    }
    isCancelledRef.current = false;
    const plan = planDuplicateRemovals(state.groups, keptBySourceKey);
    const failures: string[] = [];
    let removedCount = 0;
    let freedBytes = 0;
    for (const [index, removal] of plan.entries()) {
      if (isCancelledRef.current) {
        break;
      }
      setState({ phase: "removing", done: index, total: plan.length });
      try {
        freedBytes += await port.removeDuplicate(removal.keptId, removal.duplicate.id);
        removedCount += 1;
      } catch (error) {
        const reason = describeDesktopCommandError(error, "falha ao remover");
        failures.push(`${removal.duplicate.title}: ${reason}`);
      }
    }
    setState({ phase: "done", removedCount, freedBytes, failures });
    onLibraryChanged();
  }

  return {
    state,
    keptBySourceKey,
    scan: () => void scan(),
    removeDuplicates: () => void removeDuplicates(),
    cancel: () => {
      isCancelledRef.current = true;
    },
    keep: (sourceKey: string, mediaId: string) =>
      setKeptBySourceKey((previous) => ({ ...previous, [sourceKey]: mediaId })),
    reset: () => setState({ phase: "idle" }),
  };
}
