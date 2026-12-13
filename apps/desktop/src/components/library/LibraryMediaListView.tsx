import {
  Disc3,
  HardDrive,
  ListPlus,
  Mic,
  Pencil,
  Play,
  Plus,
  Search,
  Trash2,
  Youtube,
} from "lucide-react";
import { useState } from "react";
import { SmoothAlert } from "@/components/smoothui/SmoothAlert";
import { SmoothAnimatedTabs } from "@/components/smoothui/SmoothAnimatedTabs";
import { SmoothBadge } from "@/components/smoothui/SmoothBadge";
import { hasLocalAudio, MISSING_AUDIO_HINT, MISSING_AUDIO_LABEL } from "@/domain/localAudio";
import { SmoothButton } from "@/components/smoothui/SmoothButton";
import { formatDurationTimestamp } from "@/domain/formatDurationTimestamp";
import {
  filterLibraryMediaItems,
  type LibraryMediaItem,
  type MediaCategory,
  type MediaMetadataInput,
  type PlaylistSummary,
} from "@/domain/mediaCategorization";
import { MediaCoverThumbnail } from "./MediaCoverThumbnail";
import { MediaMetadataDialog } from "./MediaMetadataDialog";

export interface LibraryMediaListViewProps {
  items: readonly LibraryMediaItem[];
  playlists?: readonly PlaylistSummary[];
  lockedCategory?: MediaCategory;
  isLoading?: boolean;
  errorMessage?: string | null;
  onPlayItem: (item: LibraryMediaItem) => void;
  onEnqueueItem?: (item: LibraryMediaItem) => void;
  onChangeCategory: (mediaId: string, nextCategory: MediaCategory) => void;
  onDeleteItem: (mediaId: string) => void;
  onAddToPlaylist?: (playlistId: string, mediaId: string) => void;
  onSaveMetadata?: (mediaId: string, input: MediaMetadataInput) => Promise<void>;
  /** Com isto, tentar tocar uma faixa sem áudio avisa em vez de ficar desativado. */
  onMissingAudio?: (item: LibraryMediaItem) => void;
}

export function LibraryMediaListView({
  items,
  playlists = [],
  lockedCategory,
  isLoading = false,
  errorMessage = null,
  onPlayItem,
  onEnqueueItem,
  onChangeCategory,
  onDeleteItem,
  onAddToPlaylist,
  onSaveMetadata,
  onMissingAudio,
}: LibraryMediaListViewProps) {
  const [searchQuery, setSearchQuery] = useState("");
  const [tabCategory, setTabCategory] = useState<"all" | MediaCategory>("all");
  const [selectedPlaylistByMedia, setSelectedPlaylistByMedia] = useState<
    Record<string, string>
  >({});

  const [editingId, setEditingId] = useState<string | null>(null);
  const editingItem = items.find((item) => item.id === editingId);

  const effectiveCategory = lockedCategory ?? tabCategory;
  const filteredItems = filterLibraryMediaItems(items, {
    categoryFilter: effectiveCategory,
    searchQuery,
  });
  const defaultPlaylistId = playlists[0]?.id ?? "";

  if (errorMessage) {
    return (
      <SmoothAlert
        description={errorMessage}
        title="Não foi possível carregar a biblioteca local"
        variant="destructive"
      />
    );
  }

  return (
    <section className="flex flex-col gap-4">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div className="flex min-w-60 flex-1 items-center gap-2 rounded-xl border border-border bg-card px-3 py-2 focus-within:ring-2 focus-within:ring-ring">
          <Search className="size-4 shrink-0 text-muted-foreground" />
          <input
            aria-label="Buscar na biblioteca"
            className="w-full bg-transparent text-sm text-foreground outline-none placeholder:text-muted-foreground"
            onChange={(event) => setSearchQuery(event.target.value)}
            placeholder="Buscar por título ou canal..."
            type="search"
            value={searchQuery}
          />
        </div>

        {!lockedCategory ? (
          <SmoothAnimatedTabs
            activeId={tabCategory}
            ariaLabel="Filtrar biblioteca por categoria"
            items={[
              { id: "all", label: "Tudo", badgeCount: items.length },
              {
                id: "music",
                label: "Músicas",
                icon: <Disc3 className="size-3.5" />,
                badgeCount: items.filter((i) => i.category === "music").length,
              },
              {
                id: "podcast",
                label: "Podcasts",
                icon: <Mic className="size-3.5" />,
                badgeCount: items.filter((i) => i.category === "podcast").length,
              },
            ]}
            onChange={setTabCategory}
          />
        ) : null}
      </div>

      {isLoading ? (
        <div className="rounded-2xl border border-border bg-card p-6 text-sm text-muted-foreground">
          Carregando biblioteca SQLite local...
        </div>
      ) : filteredItems.length === 0 ? (
        <div className="rounded-2xl border border-dashed border-border bg-card/60 p-10 text-center">
          <p className="text-sm font-medium text-foreground">
            Nenhum áudio encontrado
          </p>
          <p className="mt-1 text-xs text-muted-foreground">
            Baixe um link do YouTube ou Google Drive ou ajuste os filtros acima.
          </p>
        </div>
      ) : (
        <ul className="flex flex-col gap-2.5">
          {filteredItems.map((item) => {
            const nextCategory: MediaCategory =
              item.category === "music" ? "podcast" : "music";
            const targetPlaylistId =
              selectedPlaylistByMedia[item.id] ?? defaultPlaylistId;

            return (
              <li
                className="flex flex-wrap items-center justify-between gap-3 rounded-2xl border border-border bg-card p-4"
                key={item.id}
              >
                <div className="flex min-w-64 flex-1 items-start gap-3">
                  <MediaCoverThumbnail
                    category={item.category}
                    className="mt-0.5"
                    coverArtPath={item.coverArtPath}
                    size="md"
                    title={item.title}
                  />
                  <div className="min-w-0 flex-1 space-y-1">
                    <p className="truncate text-sm font-semibold text-foreground">
                      {item.title}
                    </p>
                    <p className="truncate text-xs text-muted-foreground">
                      {item.author} •{" "}
                      <span className="font-mono">
                        {formatDurationTimestamp(item.durationSeconds)}
                      </span>{" "}
                      • {item.audioFormat.toUpperCase()}
                      {item.audioFormat === "flac"
                        ? " Lossless"
                        : ` ${item.bitrateKbps} kbps`}
                    </p>
                    <div className="flex flex-wrap items-center gap-1.5 pt-0.5">
                      <SmoothBadge
                        variant={
                          item.category === "podcast" ? "secondary" : "default"
                        }
                      >
                        {item.category === "podcast" ? "Podcast" : "Música"}
                      </SmoothBadge>
                      {item.isCategoryManual ? (
                        <SmoothBadge size="sm" variant="outline">
                          Manual
                        </SmoothBadge>
                      ) : null}
                      <SmoothBadge size="sm" variant="outline">
                        {item.sourceProvider === "youtube" ? (
                          <Youtube />
                        ) : (
                          <HardDrive />
                        )}
                        {item.sourceProvider === "youtube"
                          ? "YouTube"
                          : "Google Drive"}
                      </SmoothBadge>
                      {hasLocalAudio(item) ? null : (
                        <SmoothBadge size="sm" variant="outline">
                          {MISSING_AUDIO_LABEL}
                        </SmoothBadge>
                      )}
                    </div>
                  </div>
                </div>

                <div className="flex flex-wrap items-center gap-2">
                  <SmoothButton
                    color="accent"
                    disabled={!hasLocalAudio(item) && !onMissingAudio}
                    onClick={() =>
                      hasLocalAudio(item) ? onPlayItem(item) : onMissingAudio?.(item)
                    }
                    prefix={<Play />}
                    size="sm"
                    title={hasLocalAudio(item) ? undefined : MISSING_AUDIO_HINT}
                    variant="candy"
                  >
                    Reproduzir
                  </SmoothButton>

                  {onEnqueueItem ? (
                    <SmoothButton
                      aria-label={`Adicionar ${item.title} à fila`}
                      disabled={!hasLocalAudio(item)}
                      onClick={() => onEnqueueItem(item)}
                      prefix={<ListPlus />}
                      size="sm"
                      variant="ghost"
                    >
                      Na fila
                    </SmoothButton>
                  ) : null}

                  <SmoothButton
                    onClick={() => onChangeCategory(item.id, nextCategory)}
                    size="sm"
                    variant="outline"
                  >
                    {nextCategory === "podcast"
                      ? "Mover para Podcast"
                      : "Mover para Música"}
                  </SmoothButton>

                  {onAddToPlaylist && playlists.length > 0 ? (
                    <div className="flex items-center gap-1">
                      <select
                        aria-label={`Playlist para ${item.title}`}
                        className="h-9 rounded-md border border-border bg-background px-2 text-xs text-foreground"
                        onChange={(event) =>
                          setSelectedPlaylistByMedia((prev) => ({
                            ...prev,
                            [item.id]: event.target.value,
                          }))
                        }
                        value={targetPlaylistId}
                      >
                        {playlists.map((pl) => (
                          <option key={pl.id} value={pl.id}>
                            {pl.name}
                          </option>
                        ))}
                      </select>
                      <SmoothButton
                        aria-label={`Adicionar ${item.title} à playlist`}
                        onClick={() => {
                          if (targetPlaylistId) {
                            onAddToPlaylist(targetPlaylistId, item.id);
                          }
                        }}
                        size="icon-sm"
                        variant="soft"
                      >
                        <Plus />
                      </SmoothButton>
                    </div>
                  ) : null}

                  {onSaveMetadata ? (
                    <SmoothButton
                      aria-label={`Editar ${item.title}`}
                      onClick={() => setEditingId(item.id)}
                      size="icon-sm"
                      variant="ghost"
                    >
                      <Pencil />
                    </SmoothButton>
                  ) : null}

                  <SmoothButton
                    aria-label={`Remover ${item.title}`}
                    onClick={() => onDeleteItem(item.id)}
                    size="icon-sm"
                    variant="ghost"
                  >
                    <Trash2 />
                  </SmoothButton>
                </div>
              </li>
            );
          })}
        </ul>
      )}

      {editingItem && onSaveMetadata ? (
        <MediaMetadataDialog
          item={editingItem}
          key={editingItem.id}
          onClose={() => setEditingId(null)}
          onSave={(input) => onSaveMetadata(editingItem.id, input)}
        />
      ) : null}
    </section>
  );
}
