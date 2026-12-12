export interface PackageTrackPreview {
  id: string;
  title: string;
  author: string;
  durationSeconds: number;
  audioBytes: number;
  /** Aviso apenas: quem decide pular é o hash, na importação. */
  alreadyInLibrary: boolean;
}

export type PackageImportOutcome =
  | { status: "imported"; mediaId: string }
  | { status: "duplicate"; existingTitle: string };

/** `argy-pacote-AAAAMMDD-HHMMSS.zip`, como no mobile. */
export function defaultPackageName(moment: Date): string {
  const two = (value: number) => String(value).padStart(2, "0");
  const day = `${moment.getFullYear()}${two(moment.getMonth() + 1)}${two(moment.getDate())}`;
  const time = `${two(moment.getHours())}${two(moment.getMinutes())}${two(moment.getSeconds())}`;
  return `argy-pacote-${day}-${time}.zip`;
}
