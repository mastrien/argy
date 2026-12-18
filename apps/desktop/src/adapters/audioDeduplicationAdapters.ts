import { invoke } from "@tauri-apps/api/core";
import type { MediaSourceDuplicateInfo } from "@/domain/audioDuplicates";
import type { AudioDeduplicationPort } from "@/services/audioDeduplicationPort";
import type { DesktopLibraryPort } from "@/services/desktopLibraryPort";
import { isTauriRuntimeAvailable } from "./tauriDesktopLibraryAdapter";

export class TauriAudioDeduplicationAdapter implements AudioDeduplicationPort {
  async resolveSourceInfo(mediaId: string): Promise<MediaSourceDuplicateInfo | null> {
    return invoke<MediaSourceDuplicateInfo | null>("resolve_library_source_info", {
      mediaId,
    });
  }

  async removeDuplicate(keptId: string, duplicateId: string): Promise<number> {
    return invoke<number>("remove_duplicate_library_item", { keptId, duplicateId });
  }
}

/** Para navegador, testes e stories: os links canônicos e tamanhos são informados por id. */
export class InMemoryAudioDeduplicationAdapter implements AudioDeduplicationPort {
  constructor(
    private readonly library: DesktopLibraryPort,
    private readonly infoById: Readonly<Record<string, MediaSourceDuplicateInfo>> = {},
  ) {}

  async resolveSourceInfo(mediaId: string): Promise<MediaSourceDuplicateInfo | null> {
    return this.infoById[mediaId] ?? null;
  }

  async removeDuplicate(_keptId: string, duplicateId: string): Promise<number> {
    await this.library.deleteLibraryItem(duplicateId);
    return this.infoById[duplicateId]?.sizeBytes ?? 0;
  }
}

export function createDefaultAudioDeduplicationPort(
  library: DesktopLibraryPort,
): AudioDeduplicationPort {
  return isTauriRuntimeAvailable()
    ? new TauriAudioDeduplicationAdapter()
    : new InMemoryAudioDeduplicationAdapter(library);
}
