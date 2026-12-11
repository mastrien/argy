import { convertFileSrc, invoke } from "@tauri-apps/api/core";
import type {
  DownloadJobAuditEvent,
  DownloadJobRecord,
  EnqueueDownloadInput,
} from "@/domain/downloadJobModel";
import type {
  DesktopAppSettings,
  LibraryMediaItem,
  MediaCategory,
  MediaMetadataInput,
  PlaylistSummary,
} from "@/domain/mediaCategorization";
import type {
  DesktopLibraryPort,
  MediaLibraryFilterInput,
} from "@/services/desktopLibraryPort";

export function isTauriRuntimeAvailable(): boolean {
  return (
    typeof window !== "undefined" &&
    "__TAURI_INTERNALS__" in (window as unknown as Record<string, unknown>)
  );
}

export function resolvePlayableMediaSrc(filePath: string): string | null {
  const trimmed = filePath.trim();
  if (!trimmed || !isTauriRuntimeAvailable()) {
    return null;
  }
  return convertFileSrc(trimmed);
}

const DIRECT_MEDIA_PROTOCOLS = ["data:", "http://", "https://", "blob:", "asset:"];

export function resolveMediaCoverSrc(
  coverArtPath: string | null | undefined,
): string | null {
  if (!coverArtPath) {
    return null;
  }
  const trimmed = coverArtPath.trim();
  if (!trimmed) {
    return null;
  }
  const lowered = trimmed.toLowerCase();
  if (DIRECT_MEDIA_PROTOCOLS.some((prefix) => lowered.startsWith(prefix))) {
    return trimmed;
  }
  if (!isTauriRuntimeAvailable()) {
    return null;
  }
  return convertFileSrc(trimmed);
}

export class TauriDesktopLibraryAdapter implements DesktopLibraryPort {
  async listLibraryItems(
    filter?: MediaLibraryFilterInput,
  ): Promise<LibraryMediaItem[]> {
    return invoke<LibraryMediaItem[]>("list_library_items", {
      filter: filter ?? null,
    });
  }

  async setLibraryItemCategory(
    mediaId: string,
    category: MediaCategory,
  ): Promise<LibraryMediaItem> {
    return invoke<LibraryMediaItem>("set_library_item_category", {
      mediaId,
      category,
    });
  }

  async updateLibraryItemMetadata(
    mediaId: string,
    input: MediaMetadataInput,
  ): Promise<LibraryMediaItem> {
    return invoke<LibraryMediaItem>("update_library_item_metadata", {
      mediaId,
      title: input.title,
      author: input.author,
      playbackStartSeconds: input.playbackStartSeconds,
      playbackEndSeconds: input.playbackEndSeconds,
    });
  }

  async saveMediaPlaybackPosition(
    mediaId: string,
    positionSeconds: number,
  ): Promise<LibraryMediaItem> {
    return invoke<LibraryMediaItem>("save_media_playback_position", {
      mediaId,
      positionSeconds: Math.max(0, Math.floor(positionSeconds)),
    });
  }

  async deleteLibraryItem(mediaId: string): Promise<void> {
    await invoke("delete_library_item", { mediaId });
  }

  async getDesktopSettings(): Promise<DesktopAppSettings> {
    return invoke<DesktopAppSettings>("get_desktop_settings");
  }

  async saveDesktopSettings(
    settings: DesktopAppSettings,
  ): Promise<DesktopAppSettings> {
    return invoke<DesktopAppSettings>("save_desktop_settings", {
      input: settings,
    });
  }

  async createMusicPlaylist(name: string): Promise<PlaylistSummary> {
    return invoke<PlaylistSummary>("create_music_playlist", { name });
  }

  async listMusicPlaylists(): Promise<PlaylistSummary[]> {
    return invoke<PlaylistSummary[]>("list_music_playlists");
  }

  async deleteMusicPlaylist(playlistId: string): Promise<void> {
    await invoke("delete_music_playlist", { playlistId });
  }

  async addItemToMusicPlaylist(
    playlistId: string,
    mediaId: string,
  ): Promise<void> {
    await invoke("add_item_to_music_playlist", { playlistId, mediaId });
  }

  async addItemsToMusicPlaylist(
    playlistId: string,
    mediaIds: readonly string[],
  ): Promise<void> {
    await invoke("add_items_to_music_playlist", { playlistId, mediaIds });
  }

  async removeItemFromMusicPlaylist(
    playlistId: string,
    mediaId: string,
  ): Promise<void> {
    await invoke("remove_item_from_music_playlist", { playlistId, mediaId });
  }

  async listMusicPlaylistItems(
    playlistId: string,
  ): Promise<LibraryMediaItem[]> {
    return invoke<LibraryMediaItem[]>("list_music_playlist_items", {
      playlistId,
    });
  }

  async enqueueMediaDownload(
    input: EnqueueDownloadInput,
  ): Promise<DownloadJobRecord[]> {
    return invoke<DownloadJobRecord[]>("enqueue_media_download", {
      request: input,
    });
  }

  async listDownloadJobs(): Promise<DownloadJobRecord[]> {
    return invoke<DownloadJobRecord[]>("list_download_jobs");
  }

  async retryDownloadJob(jobId: string): Promise<void> {
    await invoke("retry_media_download", { jobId });
  }

  async discardDownloadTempVideo(jobId: string): Promise<void> {
    await invoke("discard_download_temp_video", { jobId });
  }

  async listDownloadJobEvents(
    jobId: string,
  ): Promise<DownloadJobAuditEvent[]> {
    return invoke<DownloadJobAuditEvent[]>("list_download_job_events", {
      jobId,
    });
  }
}
