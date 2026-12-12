import { invoke } from "@tauri-apps/api/core";
import type { PackageImportOutcome, PackageTrackPreview } from "@/domain/musicPackage";
import type { MusicPackagePort } from "@/services/musicPackagePort";
import { isTauriRuntimeAvailable } from "./tauriDesktopLibraryAdapter";

export class TauriMusicPackageAdapter implements MusicPackagePort {
  pickExportTarget(defaultName: string): Promise<string | null> {
    return invoke<string | null>("pick_music_package_target", { defaultName });
  }

  pickPackage(): Promise<string | null> {
    return invoke<string | null>("pick_music_package_source");
  }

  async beginExport(targetPath: string): Promise<void> {
    await invoke("begin_music_package_export", { targetPath });
  }

  addExportTrack(mediaId: string): Promise<boolean> {
    return invoke<boolean>("add_music_package_track", { mediaId });
  }

  finishExport(): Promise<number> {
    return invoke<number>("finish_music_package_export");
  }

  async abortExport(): Promise<void> {
    await invoke("abort_music_package_export");
  }

  inspectPackage(packagePath: string): Promise<PackageTrackPreview[]> {
    return invoke<PackageTrackPreview[]>("inspect_music_package", { packagePath });
  }

  importTrack(packagePath: string, trackId: string): Promise<PackageImportOutcome> {
    return invoke<PackageImportOutcome>("import_music_package_track", { packagePath, trackId });
  }

  async discardImported(mediaIds: readonly string[]): Promise<void> {
    await invoke("discard_imported_music_tracks", { mediaIds });
  }
}

/** Para navegador, testes e stories: nada toca o disco. */
export class InMemoryMusicPackageAdapter implements MusicPackagePort {
  readonly exportedIds: string[] = [];
  readonly discardedIds: string[] = [];

  constructor(private readonly packageTracks: readonly PackageTrackPreview[] = []) {}

  async pickExportTarget(defaultName: string): Promise<string | null> {
    return `C:/Pacotes/${defaultName}`;
  }

  async pickPackage(): Promise<string | null> {
    return "C:/Pacotes/pacote.zip";
  }

  async beginExport(): Promise<void> {
    this.exportedIds.length = 0;
  }

  async addExportTrack(mediaId: string): Promise<boolean> {
    this.exportedIds.push(mediaId);
    return true;
  }

  async finishExport(): Promise<number> {
    return this.exportedIds.length;
  }

  async abortExport(): Promise<void> {
    this.exportedIds.length = 0;
  }

  async inspectPackage(): Promise<PackageTrackPreview[]> {
    return [...this.packageTracks];
  }

  async importTrack(_path: string, trackId: string): Promise<PackageImportOutcome> {
    return { status: "imported", mediaId: `media-${trackId}` };
  }

  async discardImported(mediaIds: readonly string[]): Promise<void> {
    this.discardedIds.push(...mediaIds);
  }
}

export function createDefaultMusicPackagePort(): MusicPackagePort {
  return isTauriRuntimeAvailable()
    ? new TauriMusicPackageAdapter()
    : new InMemoryMusicPackageAdapter();
}
