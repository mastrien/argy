import type { LibraryMediaItem } from "./mediaCategorization";

export const MISSING_AUDIO_LABEL = "Só no celular";
export const MISSING_AUDIO_HINT = "O áudio desta faixa está só no celular.";

/** Entradas vindas da sincronização podem não ter o arquivo neste computador. */
export function hasLocalAudio(item: Pick<LibraryMediaItem, "filePath">): boolean {
  return item.filePath.trim().length > 0;
}
