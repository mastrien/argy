import type {
  DownloadJobAuditEvent,
  DownloadJobRecord,
  EnqueueDownloadInput,
} from "@/domain/downloadJobModel";
import {
  type DesktopAppSettings,
  filterLibraryMediaItems,
  type LibraryMediaItem,
  type MediaCategory,
  type MediaMetadataInput,
  type PlaylistSummary,
} from "@/domain/mediaCategorization";
import type {
  DesktopLibraryPort,
  MediaLibraryFilterInput,
} from "@/services/desktopLibraryPort";
import { InMemoryDownloadQueueState } from "./inMemoryDownloadQueueState";

export const DEFAULT_IN_MEMORY_SETTINGS: DesktopAppSettings = {
  outputDirectory: "C:/Argy/Audio",
  defaultAudioFormat: "mp3",
  defaultBitrateKbps: 320,
  accentColor: "pink",
};

export class InMemoryDesktopLibraryAdapter implements DesktopLibraryPort {
  private items: LibraryMediaItem[];
  private playlists: Array<{
    id: string;
    name: string;
    createdAtEpochMs: number;
    trackIds: string[];
  }>;
  private settings: DesktopAppSettings;
  private downloadQueue: InMemoryDownloadQueueState;
  private nextPlaylistSeq = 1;

  constructor(options?: {
    initialItems?: readonly LibraryMediaItem[];
    initialPlaylists?: readonly {
      id: string;
      name: string;
      createdAtEpochMs: number;
      trackIds: string[];
    }[];
    initialSettings?: DesktopAppSettings;
    initialDownloadJobs?: readonly DownloadJobRecord[];
  }) {
    this.items = [...(options?.initialItems ?? [])];
    this.playlists = (options?.initialPlaylists ?? []).map((pl) => ({
      ...pl,
      trackIds: [...pl.trackIds],
    }));
    this.settings = { ...(options?.initialSettings ?? DEFAULT_IN_MEMORY_SETTINGS) };
    this.downloadQueue = new InMemoryDownloadQueueState(
      options?.initialDownloadJobs,
    );
  }

  async listLibraryItems(
    filter?: MediaLibraryFilterInput,
  ): Promise<LibraryMediaItem[]> {
    return filterLibraryMediaItems(this.items, {
      categoryFilter: filter?.category ?? "all",
      searchQuery: filter?.searchQuery ?? "",
    });
  }

  async setLibraryItemCategory(
    mediaId: string,
    category: MediaCategory,
  ): Promise<LibraryMediaItem> {
    const index = this.items.findIndex((item) => item.id === mediaId);
    const existing = this.items[index];
    if (index < 0 || !existing) {
      throw new Error(`Áudio '${mediaId}' não encontrado.`);
    }
    const updated: LibraryMediaItem = {
      ...existing,
      category,
      isCategoryManual: true,
    };
    this.items[index] = updated;
    return updated;
  }

  async updateLibraryItemMetadata(
    mediaId: string,
    input: MediaMetadataInput,
  ): Promise<LibraryMediaItem> {
    const item = this.items.find((entry) => entry.id === mediaId);
    if (!item) {
      throw new Error("Áudio não encontrado.");
    }
    const updated = {
      ...item,
      title: input.title.trim(),
      author: input.author.trim(),
      playbackStartSeconds: input.playbackStartSeconds,
      playbackEndSeconds: input.playbackEndSeconds,
    };
    this.items = this.items.map((entry) => (entry.id === mediaId ? updated : entry));
    return updated;
  }

  async saveMediaPlaybackPosition(
    mediaId: string,
    positionSeconds: number,
  ): Promise<LibraryMediaItem> {
    const index = this.items.findIndex((item) => item.id === mediaId);
    const existing = this.items[index];
    if (index < 0 || !existing) {
      throw new Error(`Áudio '${mediaId}' não encontrado.`);
    }
    const normalized = Number.isFinite(positionSeconds)
      ? Math.max(0, Math.floor(positionSeconds))
      : 0;
    const clamped =
      existing.durationSeconds > 0
        ? Math.min(existing.durationSeconds, normalized)
        : normalized;
    const updated: LibraryMediaItem = {
      ...existing,
      lastPositionSeconds: clamped,
    };
    this.items[index] = updated;
    return updated;
  }

  async deleteLibraryItem(mediaId: string): Promise<void> {
    const previousLen = this.items.length;
    this.items = this.items.filter((item) => item.id !== mediaId);
    if (this.items.length === previousLen) {
      throw new Error(`Áudio '${mediaId}' não encontrado.`);
    }
    for (const playlist of this.playlists) {
      playlist.trackIds = playlist.trackIds.filter((id) => id !== mediaId);
    }
  }

  async getDesktopSettings(): Promise<DesktopAppSettings> {
    return { ...this.settings };
  }

  async saveDesktopSettings(
    nextSettings: DesktopAppSettings,
  ): Promise<DesktopAppSettings> {
    const trimmedDir = nextSettings.outputDirectory.trim();
    if (trimmedDir.length === 0) {
      throw new Error("A pasta de saída não pode estar vazia.");
    }
    this.settings = {
      ...nextSettings,
      outputDirectory: trimmedDir,
      accentColor: nextSettings.accentColor ?? this.settings.accentColor ?? "pink",
    };
    return { ...this.settings };
  }

  async createMusicPlaylist(name: string): Promise<PlaylistSummary> {
    const trimmed = name.trim();
    if (trimmed.length === 0) {
      throw new Error("O nome da playlist não pode estar vazio.");
    }
    const createdAtEpochMs = Date.now();
    const id = `pl-mem-${this.nextPlaylistSeq}`;
    this.nextPlaylistSeq += 1;
    this.playlists.unshift({ id, name: trimmed, createdAtEpochMs, trackIds: [] });
    return { id, name: trimmed, trackCount: 0, createdAtEpochMs };
  }

  async listMusicPlaylists(): Promise<PlaylistSummary[]> {
    return this.playlists.map((pl) => ({
      id: pl.id,
      name: pl.name,
      trackCount: pl.trackIds.length,
      createdAtEpochMs: pl.createdAtEpochMs,
      previewCovers: pl.trackIds
        .map((trackId) => this.items.find((item) => item.id === trackId))
        .filter((item): item is LibraryMediaItem => item !== undefined)
        .slice(0, 4)
        .map((item) => ({ coverArtPath: item.coverArtPath, category: item.category })),
    }));
  }

  async deleteMusicPlaylist(playlistId: string): Promise<void> {
    this.playlists = this.playlists.filter((pl) => pl.id !== playlistId);
  }

  async addItemToMusicPlaylist(
    playlistId: string,
    mediaId: string,
  ): Promise<void> {
    const playlist = this.playlists.find((pl) => pl.id === playlistId);
    if (!playlist) {
      throw new Error(`Playlist '${playlistId}' não encontrada.`);
    }
    if (!this.items.some((item) => item.id === mediaId)) {
      throw new Error(`Áudio '${mediaId}' não encontrado.`);
    }
    if (!playlist.trackIds.includes(mediaId)) {
      playlist.trackIds.push(mediaId);
    }
  }

  async addItemsToMusicPlaylist(
    playlistId: string,
    mediaIds: readonly string[],
  ): Promise<void> {
    for (const mediaId of mediaIds) {
      await this.addItemToMusicPlaylist(playlistId, mediaId);
    }
  }

  async removeItemFromMusicPlaylist(
    playlistId: string,
    mediaId: string,
  ): Promise<void> {
    const playlist = this.playlists.find((pl) => pl.id === playlistId);
    if (playlist) {
      playlist.trackIds = playlist.trackIds.filter((id) => id !== mediaId);
    }
  }

  async listMusicPlaylistItems(
    playlistId: string,
  ): Promise<LibraryMediaItem[]> {
    const playlist = this.playlists.find((pl) => pl.id === playlistId);
    if (!playlist) {
      return [];
    }
    const byId = new Map(this.items.map((item) => [item.id, item]));
    return playlist.trackIds
      .map((id) => byId.get(id))
      .filter((item): item is LibraryMediaItem => item !== undefined);
  }

  async enqueueMediaDownload(
    input: EnqueueDownloadInput,
  ): Promise<DownloadJobRecord[]> {
    return this.downloadQueue.enqueue(input, this.settings, (newItem) => {
      this.items.unshift(newItem);
    });
  }

  async listDownloadJobs(): Promise<DownloadJobRecord[]> {
    return this.downloadQueue.listJobs();
  }

  async retryDownloadJob(jobId: string): Promise<void> {
    this.downloadQueue.retry(jobId);
  }

  async discardDownloadTempVideo(jobId: string): Promise<void> {
    this.downloadQueue.discardTempVideo(jobId);
  }

  async listDownloadJobEvents(
    jobId: string,
  ): Promise<DownloadJobAuditEvent[]> {
    return this.downloadQueue.listEvents(jobId);
  }
}
