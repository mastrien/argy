import type { MediaSourceDuplicateInfo } from "@/domain/audioDuplicates";

export interface AudioDeduplicationPort {
  /** `null` quando o arquivo não existe ou o link não identifica a origem. */
  resolveSourceInfo(mediaId: string): Promise<MediaSourceDuplicateInfo | null>;
  /** Remove a cópia, passa as playlists para a mantida e devolve os bytes livres. */
  removeDuplicate(keptId: string, duplicateId: string): Promise<number>;
}
