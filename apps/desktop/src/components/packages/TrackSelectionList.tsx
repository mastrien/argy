import { useState } from "react";
import { SmoothButton } from "@/components/smoothui/SmoothButton";

export interface SelectableTrack {
  id: string;
  title: string;
  detail: string;
  /** Padrão: marcada. */
  initiallySelected?: boolean;
}

export interface TrackSelectionListProps {
  tracks: readonly SelectableTrack[];
  confirmLabel: string;
  onConfirm: (ids: readonly string[]) => void;
  onCancel: () => void;
}

export function TrackSelectionList({
  tracks,
  confirmLabel,
  onConfirm,
  onCancel,
}: TrackSelectionListProps) {
  const [selected, setSelected] = useState<ReadonlySet<string>>(
    () =>
      new Set(tracks.filter((track) => track.initiallySelected !== false).map((t) => t.id)),
  );
  const isAllSelected = tracks.length > 0 && selected.size === tracks.length;

  function toggle(id: string) {
    setSelected((previous) => {
      const next = new Set(previous);
      if (!next.delete(id)) {
        next.add(id);
      }
      return next;
    });
  }

  return (
    <div className="flex flex-col gap-3">
      {tracks.length === 0 ? (
        <p className="py-4 text-center text-xs text-muted-foreground">Nenhuma faixa.</p>
      ) : (
        <ul className="flex max-h-72 flex-col gap-1.5 overflow-y-auto">
          {tracks.map((track) => (
            <li key={track.id}>
              <label className="flex cursor-pointer items-center gap-3 rounded-xl border border-border bg-background/60 px-3 py-2">
                <input
                  checked={selected.has(track.id)}
                  onChange={() => toggle(track.id)}
                  type="checkbox"
                />
                <span className="min-w-0 flex-1">
                  <span className="block truncate text-sm font-medium text-foreground">
                    {track.title}
                  </span>
                  <span className="block truncate text-xs text-muted-foreground">
                    {track.detail}
                  </span>
                </span>
              </label>
            </li>
          ))}
        </ul>
      )}
      <div className="flex flex-wrap items-center justify-between gap-2">
        <SmoothButton
          disabled={tracks.length === 0}
          onClick={() =>
            setSelected(new Set(isAllSelected ? [] : tracks.map((track) => track.id)))
          }
          size="sm"
          variant="outline"
        >
          {isAllSelected ? "Desmarcar tudo" : "Selecionar tudo"}
        </SmoothButton>
        <div className="flex gap-2">
          <SmoothButton onClick={onCancel} size="sm" variant="ghost">
            Cancelar
          </SmoothButton>
          <SmoothButton
            color="accent"
            disabled={selected.size === 0}
            onClick={() =>
              onConfirm(tracks.map((track) => track.id).filter((id) => selected.has(id)))
            }
            size="sm"
            variant="candy"
          >
            {confirmLabel} ({selected.size})
          </SmoothButton>
        </div>
      </div>
    </div>
  );
}
