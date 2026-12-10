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

export interface MediaLibraryFilterInput {
  category?: MediaCategory;
  searchQuery?: string;
}

export interface DesktopLibraryPort {
  listLibraryItems(filter?: MediaLibraryFilterInput): Promise<LibraryMediaItem[]>;
  setLibraryItemCategory(
    mediaId: string,
    category: MediaCategory,
  ): Promise<LibraryMediaItem>;
  updateLibraryItemMetadata(
    mediaId: string,
    input: MediaMetadataInput,
  ): Promise<LibraryMediaItem>;
  saveMediaPlaybackPosition(
    mediaId: string,
    positionSeconds: number,
  ): Promise<LibraryMediaItem>;
  deleteLibraryItem(mediaId: string): Promise<void>;
  getDesktopSettings(): Promise<DesktopAppSettings>;
  saveDesktopSettings(
    settings: DesktopAppSettings,
  ): Promise<DesktopAppSettings>;
  createMusicPlaylist(name: string): Promise<PlaylistSummary>;
  listMusicPlaylists(): Promise<PlaylistSummary[]>;
  deleteMusicPlaylist(playlistId: string): Promise<void>;
  addItemToMusicPlaylist(playlistId: string, mediaId: string): Promise<void>;
  addItemsToMusicPlaylist(
    playlistId: string,
    mediaIds: readonly string[],
  ): Promise<void>;
  removeItemFromMusicPlaylist(
    playlistId: string,
    mediaId: string,
  ): Promise<void>;
  listMusicPlaylistItems(playlistId: string): Promise<LibraryMediaItem[]>;
  enqueueMediaDownload(input: EnqueueDownloadInput): Promise<DownloadJobRecord[]>;
  listDownloadJobs(): Promise<DownloadJobRecord[]>;
  retryDownloadJob(jobId: string): Promise<void>;
  discardDownloadTempVideo(jobId: string): Promise<void>;
  listDownloadJobEvents(jobId: string): Promise<DownloadJobAuditEvent[]>;
}
