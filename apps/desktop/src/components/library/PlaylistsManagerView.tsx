import {
  ListEnd,
  ListPlus,
  ListStart,
  Play,
  Plus,
  Trash2,
} from "lucide-react";
import { type FormEvent, useState } from "react";
import { SmoothAlert } from "@/components/smoothui/SmoothAlert";
import { SmoothBadge } from "@/components/smoothui/SmoothBadge";
import { SmoothButton } from "@/components/smoothui/SmoothButton";
import { formatDurationTimestamp } from "@/domain/formatDurationTimestamp";
import { hasLocalAudio, MISSING_AUDIO_LABEL } from "@/domain/localAudio";
import type {
  LibraryMediaItem,
  PlaylistSummary,
} from "@/domain/mediaCategorization";
import { mergeClassNames } from "@/lib/mergeClassNames";
import { MediaCoverThumbnail } from "./MediaCoverThumbnail";
import { PlaylistCoverMosaic } from "./PlaylistCoverMosaic";
import { PlaylistDeleteConfirmationDialog } from "./PlaylistDeleteConfirmationDialog";
import { PlaylistTrackPickerDialog } from "./PlaylistTrackPickerDialog";

export interface PlaylistsManagerViewProps {
  playlists: readonly PlaylistSummary[];
  selectedPlaylistId: string | null;
  selectedTracks: readonly LibraryMediaItem[];
  errorMessage?: string | null;
  onSelectPlaylist: (playlistId: string) => void;
  onCreatePlaylist: (name: string) => void;
  onDeletePlaylist: (playlistId: string) => void;
  onRemoveTrack: (playlistId: string, mediaId: string) => void;
  onPlayTrack: (item: LibraryMediaItem) => void;
  onPlayPlaylist?: (
    playlist: PlaylistSummary,
    tracks: readonly LibraryMediaItem[],
  ) => void;
  onEnqueueTrack?: (item: LibraryMediaItem, placement: "next" | "end") => void;
  libraryItems?: readonly LibraryMediaItem[];
  onAddTracks?: (playlistId: string, mediaIds: readonly string[]) => Promise<void>;
  onMissingAudio?: (item: LibraryMediaItem) => void;
}

export function PlaylistsManagerView({
  playlists,
  selectedPlaylistId,
  selectedTracks,
  errorMessage = null,
  onSelectPlaylist,
  onCreatePlaylist,
  onDeletePlaylist,
  onRemoveTrack,
  onPlayTrack,
  onPlayPlaylist,
  onEnqueueTrack,
  libraryItems = [],
  onAddTracks,
  onMissingAudio,
}: PlaylistsManagerViewProps) {
  const [newPlaylistName, setNewPlaylistName] = useState("");
  const [pendingDeletionId, setPendingDeletionId] = useState<string | null>(null);
  const pendingDeletion = playlists.find((pl) => pl.id === pendingDeletionId);
  const [isPickingTracks, setIsPickingTracks] = useState(false);
  const canCreate = newPlaylistName.trim().length > 0;
  const activePlaylist = playlists.find((pl) => pl.id === selectedPlaylistId);

  function handleCreateSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const trimmed = newPlaylistName.trim();
    if (!trimmed) {
      return;
    }
    onCreatePlaylist(trimmed);
    setNewPlaylistName("");
  }

  return (
    <section className="flex flex-col gap-4">
      {errorMessage ? (
        <SmoothAlert
          description={errorMessage}
          title="Erro ao gerenciar playlists"
          variant="destructive"
        />
      ) : null}

      <form
        className="flex flex-wrap items-center gap-2 rounded-2xl border border-border bg-card p-3"
        onSubmit={handleCreateSubmit}
      >
        <input
          aria-label="Nome da nova playlist"
          className="min-w-52 flex-1 rounded-xl border border-border bg-background px-3 py-2 text-sm text-foreground outline-none focus:ring-2 focus:ring-ring"
          onChange={(event) => setNewPlaylistName(event.target.value)}
          placeholder="Nome da nova playlist (ex.: Foco Noturno)..."
          type="text"
          value={newPlaylistName}
        />
        <SmoothButton
          color="accent"
          disabled={!canCreate}
          prefix={<Plus />}
          size="sm"
          type="submit"
          variant="candy"
        >
          Criar playlist
        </SmoothButton>
      </form>

      {playlists.length === 0 ? (
        <div className="rounded-2xl border border-dashed border-border bg-card/60 p-10 text-center">
          <p className="text-sm font-medium text-foreground">
            Nenhuma playlist criada ainda
          </p>
          <p className="mt-1 text-xs text-muted-foreground">
            Crie uma playlist acima para organizar músicas da sua biblioteca local.
          </p>
        </div>
      ) : (
        <div className="grid gap-4 lg:grid-cols-[260px_1fr]">
          <ul className="flex flex-col gap-1.5 rounded-2xl border border-border bg-card p-3">
            {playlists.map((playlist) => {
              const isSelected = playlist.id === selectedPlaylistId;
              return (
                <li className="flex items-center gap-1" key={playlist.id}>
                  <button
                    className={mergeClassNames(
                      "flex flex-1 cursor-pointer items-center justify-between gap-2 rounded-xl px-3 py-2 text-left text-sm transition-colors",
                      isSelected
                        ? "bg-brand/15 font-medium text-brand"
                        : "text-foreground hover:bg-secondary",
                    )}
                    onClick={() => onSelectPlaylist(playlist.id)}
                    type="button"
                  >
                    <span className="flex min-w-0 items-center gap-2">
                      <PlaylistCoverMosaic covers={playlist.previewCovers} size="sm" />
                      <span className="truncate">{playlist.name}</span>
                    </span>
                    <SmoothBadge size="sm" variant="outline">
                      {playlist.trackCount}
                    </SmoothBadge>
                  </button>
                  <SmoothButton
                    aria-label={`Excluir playlist ${playlist.name}`}
                    onClick={() => setPendingDeletionId(playlist.id)}
                    size="icon-sm"
                    variant="ghost"
                  >
                    <Trash2 />
                  </SmoothButton>
                </li>
              );
            })}
          </ul>

          <div className="rounded-2xl border border-border bg-card p-4">
            <div className="flex flex-wrap items-center justify-between gap-2">
              {activePlaylist ? (
                <PlaylistCoverMosaic covers={activePlaylist.previewCovers} />
              ) : null}
              <h2 className="text-sm font-semibold text-foreground">
                {activePlaylist ? activePlaylist.name : "Selecione uma playlist"}
              </h2>
              {activePlaylist && onAddTracks ? (
                <SmoothButton
                  className="ml-auto"
                  onClick={() => setIsPickingTracks(true)}
                  prefix={<ListPlus />}
                  size="xs"
                  variant="outline"
                >
                  Adicionar músicas
                </SmoothButton>
              ) : null}
              {activePlaylist && selectedTracks.length > 0 && onPlayPlaylist ? (
                <SmoothButton
                  color="accent"
                  disabled={!selectedTracks.some(hasLocalAudio)}
                  onClick={() => onPlayPlaylist(activePlaylist, selectedTracks)}
                  prefix={<Play />}
                  size="xs"
                  variant="candy"
                >
                  Reproduzir playlist
                </SmoothButton>
              ) : null}
            </div>
            {selectedTracks.length === 0 ? (
              <p className="mt-3 text-xs text-muted-foreground">
                Nenhuma faixa adicionada nesta playlist.
              </p>
            ) : (
              <ul className="mt-3 flex flex-col gap-2">
                {selectedTracks.map((track) => (
                  <li
                    className="flex items-center justify-between gap-3 rounded-xl border border-border bg-background/60 px-3 py-2"
                    key={track.id}
                  >
                    <div className="flex min-w-0 items-center gap-2.5">
                      <MediaCoverThumbnail
                        category={track.category}
                        coverArtPath={track.coverArtPath}
                        size="sm"
                        title={track.title}
                      />
                      <div className="min-w-0">
                        <p className="truncate text-sm font-medium text-foreground">
                          {track.title}
                        </p>
                        <p className="truncate text-xs text-muted-foreground">
                          {hasLocalAudio(track) ? "" : `${MISSING_AUDIO_LABEL} • `}
                          {track.author} •{" "}
                          {formatDurationTimestamp(track.durationSeconds)}
                        </p>
                      </div>
                    </div>
                    <div className="flex items-center gap-1.5">
                      <SmoothButton
                        aria-label={`Tocar ${track.title}`}
                        disabled={!hasLocalAudio(track) && !onMissingAudio}
                        color="accent"
                        onClick={() =>
                          hasLocalAudio(track) ? onPlayTrack(track) : onMissingAudio?.(track)
                        }
                        size="icon-sm"
                        variant="candy"
                      >
                        <Play />
                      </SmoothButton>
                      {onEnqueueTrack ? (
                        <>
                          <SmoothButton
                            aria-label={`Tocar ${track.title} em seguida`}
                            disabled={!hasLocalAudio(track)}
                            onClick={() => onEnqueueTrack(track, "next")}
                            size="icon-sm"
                            title="Tocar em seguida"
                            variant="ghost"
                          >
                            <ListStart />
                          </SmoothButton>
                          <SmoothButton
                            aria-label={`Adicionar ${track.title} à fila`}
                            disabled={!hasLocalAudio(track)}
                            onClick={() => onEnqueueTrack(track, "end")}
                            size="icon-sm"
                            title="Adicionar à fila"
                            variant="ghost"
                          >
                            <ListEnd />
                          </SmoothButton>
                        </>
                      ) : null}
                      {activePlaylist ? (
                        <SmoothButton
                          aria-label={`Remover ${track.title} da playlist`}
                          onClick={() =>
                            onRemoveTrack(activePlaylist.id, track.id)
                          }
                          size="icon-sm"
                          variant="ghost"
                        >
                          <Trash2 />
                        </SmoothButton>
                      ) : null}
                    </div>
                  </li>
                ))}
              </ul>
            )}
          </div>
        </div>
      )}

      {isPickingTracks && activePlaylist && onAddTracks ? (
        <PlaylistTrackPickerDialog
          items={libraryItems}
          key={activePlaylist.id}
          onAdd={(mediaIds) => onAddTracks(activePlaylist.id, mediaIds)}
          onClose={() => setIsPickingTracks(false)}
          playlistName={activePlaylist.name}
          trackIdsInPlaylist={selectedTracks.map((track) => track.id)}
        />
      ) : null}

      {pendingDeletion ? (
        <PlaylistDeleteConfirmationDialog
          key={pendingDeletion.id}
          onCancel={() => setPendingDeletionId(null)}
          onConfirm={() => {
            setPendingDeletionId(null);
            onDeletePlaylist(pendingDeletion.id);
          }}
          playlist={pendingDeletion}
        />
      ) : null}
    </section>
  );
}
