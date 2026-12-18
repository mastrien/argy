import { useMemo } from "react";
import { hasLocalAudio } from "@/domain/localAudio";
import type { LibraryMediaItem } from "@/domain/mediaCategorization";
import type { AudioDeduplicationPort } from "@/services/audioDeduplicationPort";
import { AudioDeduplicationView } from "./AudioDeduplicationView";
import { useAudioDeduplication } from "./useAudioDeduplication";

export interface AudioDeduplicationSectionProps {
  port: AudioDeduplicationPort;
  items: readonly LibraryMediaItem[];
  onLibraryChanged: () => void;
}

export function AudioDeduplicationSection({
  port,
  items,
  onLibraryChanged,
}: AudioDeduplicationSectionProps) {
  // Uma entrada sem áudio não é um arquivo ilegível: não há o que comparar.
  const local = useMemo(() => items.filter(hasLocalAudio), [items]);
  const dedup = useAudioDeduplication({ port, items: local, onLibraryChanged });
  return (
    <AudioDeduplicationView
      keptBySourceKey={dedup.keptBySourceKey}
      libraryCount={local.length}
      onCancel={dedup.cancel}
      onClose={dedup.reset}
      onKeep={dedup.keep}
      onRemove={dedup.removeDuplicates}
      onScan={dedup.scan}
      state={dedup.state}
    />
  );
}
