import { ListMusic, Play, Shuffle, Trash2, X } from "lucide-react";
import { MediaCoverThumbnail } from "@/components/library/MediaCoverThumbnail";
import { SmoothBadge } from "@/components/smoothui/SmoothBadge";
import { SmoothButton } from "@/components/smoothui/SmoothButton";
import { formatDurationTimestamp } from "@/domain/formatDurationTimestamp";
import type { LibraryMediaItem } from "@/domain/mediaCategorization";
import { mergeClassNames } from "@/lib/mergeClassNames";

export interface PlayerQueueDrawerProps {
  tracks: readonly LibraryMediaItem[];
  activeTrackId?: string | null;
  shuffleEnabled?: boolean;
  activePlaylistName?: string | null;
  isOpen: boolean;
  onSelectTrack: (track: LibraryMediaItem) => void;
  onRemoveTrack: (mediaId: string) => void;
  onToggleShuffle?: () => void;
  onClose: () => void;
}

export function PlayerQueueDrawer({
  tracks,
  activeTrackId = null,
  shuffleEnabled = false,
  activePlaylistName = null,
  isOpen,
  onSelectTrack,
  onRemoveTrack,
  onToggleShuffle,
  onClose,
}: PlayerQueueDrawerProps) {
  if (!isOpen) {
    return null;
  }

  return (
    <section
      aria-label="Fila de reprodução"
      className="rounded-xl border border-border bg-card p-3.5 shadow-sm"
    >
      <div className="mb-3 flex flex-wrap items-center justify-between gap-2">
        <div className="flex flex-wrap items-center gap-2">
          <ListMusic className="size-4 text-brand-ink" />
          <h3 className="text-xs font-semibold uppercase tracking-wide text-foreground">
            Fila de reprodução
          </h3>
          <SmoothBadge size="sm" variant="secondary">
            {tracks.length} {tracks.length === 1 ? "faixa" : "faixas"}
          </SmoothBadge>
          {activePlaylistName ? (
            <SmoothBadge size="sm" variant="outline">
              Playlist: {activePlaylistName}
            </SmoothBadge>
          ) : null}
        </div>

        <div className="flex items-center gap-1.5">
          {onToggleShuffle ? (
            <SmoothButton
              aria-pressed={shuffleEnabled}
              onClick={onToggleShuffle}
              prefix={<Shuffle />}
              size="xs"
              variant={shuffleEnabled ? "soft" : "ghost"}
            >
              {shuffleEnabled ? "Aleatório ativo" : "Aleatório"}
            </SmoothButton>
          ) : null}
          <SmoothButton
            aria-label="Fechar fila de reprodução"
            onClick={onClose}
            size="icon-sm"
            variant="ghost"
          >
            <X className="size-4" />
          </SmoothButton>
        </div>
      </div>

      {tracks.length === 0 ? (
        <p className="rounded-lg border border-dashed border-border px-3 py-4 text-center text-xs text-muted-foreground">
          A fila de reprodução está vazia. Reproduza uma música, podcast ou
          playlist para começar.
        </p>
      ) : (
        <ul className="max-h-48 space-y-1.5 overflow-y-auto pr-1">
          {tracks.map((track, index) => {
            const isCurrent = track.id === activeTrackId;
            return (
              <li
                className={mergeClassNames(
                  "flex items-center justify-between gap-2 rounded-lg border px-2.5 py-2 text-xs transition-colors",
                  isCurrent
                    ? "border-brand/40 bg-brand/10"
                    : "border-border/80 bg-background/60 hover:bg-muted/40",
                )}
                key={track.id}
              >
                <div className="flex min-w-0 flex-1 items-center gap-2.5">
                  <span className="w-5 shrink-0 font-mono text-[11px] text-muted-foreground">
                    {index + 1}.
                  </span>
                  <MediaCoverThumbnail
                    category={track.category}
                    coverArtPath={track.coverArtPath}
                    size="xs"
                    title={track.title}
                  />
                  <div className="min-w-0 flex-1">
                    <div className="flex items-center gap-2">
                      <span className="truncate font-medium text-foreground">
                        {track.title}
                      </span>
                      {isCurrent ? (
                        <SmoothBadge size="sm" variant="success">
                          Tocando
                        </SmoothBadge>
                      ) : null}
                    </div>
                    <p className="truncate text-[11px] text-muted-foreground">
                      {track.author} · {formatDurationTimestamp(track.durationSeconds)}
                    </p>
                  </div>
                </div>

                <div className="flex shrink-0 items-center gap-1">
                  {!isCurrent ? (
                    <SmoothButton
                      aria-label={`Tocar ${track.title} agora`}
                      onClick={() => onSelectTrack(track)}
                      size="icon-sm"
                      variant="ghost"
                    >
                      <Play className="size-3.5" />
                    </SmoothButton>
                  ) : null}
                  <SmoothButton
                    aria-label={`Remover ${track.title} da fila`}
                    onClick={() => onRemoveTrack(track.id)}
                    size="icon-sm"
                    variant="ghost"
                  >
                    <Trash2 className="size-3.5 text-muted-foreground" />
                  </SmoothButton>
                </div>
              </li>
            );
          })}
        </ul>
      )}
    </section>
  );
}
