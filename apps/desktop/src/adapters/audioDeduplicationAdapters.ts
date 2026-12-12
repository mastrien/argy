import { invoke } from "@tauri-apps/api/core";
import type { HashedAudio } from "@/domain/audioDuplicates";
import type { AudioDeduplicationPort } from "@/services/audioDeduplicationPort";
import type { DesktopLibraryPort } from "@/services/desktopLibraryPort";
import { isTauriRuntimeAvailable } from "./tauriDesktopLibraryAdapter";

export class TauriAudioDeduplicationAdapter implements AudioDeduplicationPort {
  async resolveAudioHash(mediaId: string): Promise<HashedAudio | null> {
    return invoke<HashedAudio | null>("resolve_library_audio_hash", { mediaId });
  }

  async removeDuplicate(keptId: string, duplicateId: string): Promise<number> {
    return invoke<number>("remove_duplicate_library_item", { keptId, duplicateId });
  }
}

/** Para navegador, testes e stories: os hashes são informados por id. */
export class InMemoryAudioDeduplicationAdapter implements AudioDeduplicationPort {
  constructor(
    private readonly library: DesktopLibraryPort,
    private readonly hashes: Readonly<Record<string, HashedAudio>> = {},
  ) {}

  async resolveAudioHash(mediaId: string): Promise<HashedAudio | null> {
    return this.hashes[mediaId] ?? null;
  }

  async removeDuplicate(_keptId: string, duplicateId: string): Promise<number> {
    await this.library.deleteLibraryItem(duplicateId);
    return this.hashes[duplicateId]?.sizeBytes ?? 0;
  }
}

export function createDefaultAudioDeduplicationPort(
  library: DesktopLibraryPort,
): AudioDeduplicationPort {
  return isTauriRuntimeAvailable()
    ? new TauriAudioDeduplicationAdapter()
    : new InMemoryAudioDeduplicationAdapter(library);
}
