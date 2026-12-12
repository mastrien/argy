import type { HashedAudio } from "@/domain/audioDuplicates";

export interface AudioDeduplicationPort {
  /** `null` quando o arquivo não existe ou não pode ser lido. */
  resolveAudioHash(mediaId: string): Promise<HashedAudio | null>;
  /** Remove a cópia, passa as playlists para a mantida e devolve os bytes livres. */
  removeDuplicate(keptId: string, duplicateId: string): Promise<number>;
}
