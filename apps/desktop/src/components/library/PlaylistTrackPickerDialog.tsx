import { useEffect, useId, useRef, useState } from "react";
import { useModalDialogKeyboard } from "@/components/shared/useModalDialogKeyboard";
import { SmoothAlert } from "@/components/smoothui/SmoothAlert";
import { SmoothButton } from "@/components/smoothui/SmoothButton";
import { describeDesktopCommandError } from "@/domain/describeDesktopCommandError";
import {
  filterLibraryMediaItems,
  type LibraryMediaItem,
  type MediaCategory,
} from "@/domain/mediaCategorization";
import { PlaylistTrackPickerList } from "./PlaylistTrackPickerList";

export interface PlaylistTrackPickerDialogProps {
  playlistName: string;
  items: readonly LibraryMediaItem[];
  trackIdsInPlaylist: readonly string[];
  initialError?: string | null;
  initialSaving?: boolean;
  onClose: () => void;
  onAdd: (mediaIds: readonly string[]) => Promise<void>;
}

const FIELD_CLASS =
  "rounded-xl border border-border bg-background px-3 py-2 text-sm text-foreground outline-none focus:ring-2 focus:ring-ring";

export function PlaylistTrackPickerDialog({
  playlistName,
  items,
  trackIdsInPlaylist,
  initialError = null,
  initialSaving = false,
  onClose,
  onAdd,
}: PlaylistTrackPickerDialogProps) {
  const [query, setQuery] = useState("");
  const [category, setCategory] = useState<"all" | MediaCategory>("all");
  // A ordem de inserção é a ordem em que as faixas entram na playlist.
  const [selectedIds, setSelectedIds] = useState<readonly string[]>([]);
  const [isSaving, setIsSaving] = useState(initialSaving);
  const [errorMessage, setErrorMessage] = useState(initialError);
  const dialogRef = useRef<HTMLDivElement>(null);
  const searchRef = useRef<HTMLInputElement>(null);
  const headingId = useId();
  useModalDialogKeyboard(dialogRef, isSaving ? ignoreCancel : onClose);

  useEffect(() => {
    searchRef.current?.focus();
  }, []);

  const inPlaylist = new Set(trackIdsInPlaylist);
  const visible = filterLibraryMediaItems(items, {
    categoryFilter: category,
    searchQuery: query,
  });
  const pickableIds = visible.map((item) => item.id).filter((id) => !inPlaylist.has(id));
  const areAllVisibleSelected =
    pickableIds.length > 0 && pickableIds.every((id) => selectedIds.includes(id));

  function toggle(mediaId: string) {
    setSelectedIds((previous) =>
      previous.includes(mediaId)
        ? previous.filter((id) => id !== mediaId)
        : [...previous, mediaId],
    );
  }

  // Só mexe no que a busca e o filtro mostram; o resto da seleção fica.
  function toggleAllVisible() {
    setSelectedIds((previous) =>
      areAllVisibleSelected
        ? previous.filter((id) => !pickableIds.includes(id))
        : [...previous, ...pickableIds.filter((id) => !previous.includes(id))],
    );
  }

  async function handleAdd() {
    setIsSaving(true);
    setErrorMessage(null);
    try {
      await onAdd(selectedIds);
      onClose();
    } catch (error) {
      setErrorMessage(describeDesktopCommandError(error, "Falha ao adicionar."));
      setIsSaving(false);
    }
  }

  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 p-4">
      <div
        aria-labelledby={headingId}
        aria-modal="true"
        className="flex max-h-full w-full max-w-lg flex-col gap-3 rounded-2xl border border-border bg-card p-5 shadow-xl"
        ref={dialogRef}
        role="dialog"
      >
        <h2 className="text-base font-semibold break-words text-foreground" id={headingId}>
          Adicionar a "{playlistName}"
        </h2>
        <div className="flex flex-wrap gap-2">
          <input
            aria-label="Buscar faixas"
            className={`${FIELD_CLASS} min-w-40 flex-1`}
            onChange={(event) => setQuery(event.target.value)}
            placeholder="Buscar por título ou autor..."
            ref={searchRef}
            type="search"
            value={query}
          />
          <select
            aria-label="Categoria"
            className={FIELD_CLASS}
            onChange={(event) => setCategory(event.target.value as "all" | MediaCategory)}
            value={category}
          >
            <option value="all">Tudo</option>
            <option value="music">Músicas</option>
            <option value="podcast">Podcasts</option>
          </select>
        </div>
        <PlaylistTrackPickerList
          disabled={isSaving}
          emptyMessage={items.length === 0 ? "Sua biblioteca está vazia." : undefined}
          idsInPlaylist={inPlaylist}
          items={visible}
          onToggle={toggle}
          selectedIds={selectedIds}
        />
        {errorMessage ? (
          <SmoothAlert
            description={errorMessage}
            title="Não foi possível adicionar"
            variant="destructive"
          />
        ) : null}
        <div className="flex flex-wrap items-center justify-between gap-2">
          <SmoothButton
            disabled={isSaving || pickableIds.length === 0}
            onClick={toggleAllVisible}
            size="sm"
            variant="outline"
          >
            {areAllVisibleSelected ? "Desmarcar visíveis" : "Selecionar visíveis"}
          </SmoothButton>
          <div className="flex gap-2">
            <SmoothButton disabled={isSaving} onClick={onClose} size="sm" variant="ghost">
              Cancelar
            </SmoothButton>
            <SmoothButton
              color="accent"
              disabled={selectedIds.length === 0}
              loading={isSaving}
              onClick={() => void handleAdd()}
              size="sm"
              variant="candy"
            >
              Adicionar ({selectedIds.length})
            </SmoothButton>
          </div>
        </div>
      </div>
    </div>
  );
}

function ignoreCancel() {}
