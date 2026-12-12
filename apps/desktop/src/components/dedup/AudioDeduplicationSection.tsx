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
  const dedup = useAudioDeduplication({ port, items, onLibraryChanged });
  return (
    <AudioDeduplicationView
      keptByHash={dedup.keptByHash}
      libraryCount={items.length}
      onCancel={dedup.cancel}
      onClose={dedup.reset}
      onKeep={dedup.keep}
      onRemove={dedup.removeDuplicates}
      onScan={dedup.scan}
      state={dedup.state}
    />
  );
}
