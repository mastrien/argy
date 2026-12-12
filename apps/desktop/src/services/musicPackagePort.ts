import type { PackageImportOutcome, PackageTrackPreview } from "@/domain/musicPackage";

export interface MusicPackagePort {
  /** `null` quando o usuário fecha o seletor. */
  pickExportTarget(defaultName: string): Promise<string | null>;
  pickPackage(): Promise<string | null>;
  beginExport(targetPath: string): Promise<void>;
  /** `false` quando o áudio não está no disco. */
  addExportTrack(mediaId: string): Promise<boolean>;
  finishExport(): Promise<number>;
  abortExport(): Promise<void>;
  inspectPackage(packagePath: string): Promise<PackageTrackPreview[]>;
  importTrack(packagePath: string, trackId: string): Promise<PackageImportOutcome>;
  discardImported(mediaIds: readonly string[]): Promise<void>;
}
