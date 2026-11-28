import { invoke } from "@tauri-apps/api/core";
import type {
  DesktopAppSettings,
  LibraryMediaItem,
  MediaCategory,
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
}
