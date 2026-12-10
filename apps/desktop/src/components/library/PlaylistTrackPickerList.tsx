import { formatDurationTimestamp } from "@/domain/formatDurationTimestamp";
import type { LibraryMediaItem } from "@/domain/mediaCategorization";

export interface PlaylistTrackPickerListProps {
  items: readonly LibraryMediaItem[];
  idsInPlaylist: ReadonlySet<string>;
  selectedIds: readonly string[];
  disabled?: boolean;
  emptyMessage?: string;
  onToggle: (mediaId: string) => void;
}

export function PlaylistTrackPickerList({
  items,
  idsInPlaylist,
  selectedIds,
  disabled = false,
  emptyMessage = "Nenhuma faixa encontrada.",
  onToggle,
}: PlaylistTrackPickerListProps) {
  if (items.length === 0) {
    return <p className="py-6 text-center text-xs text-muted-foreground">{emptyMessage}</p>;
  }
  return (
    <ul className="flex max-h-72 min-h-24 flex-col gap-1.5 overflow-y-auto">
      {items.map((item) => {
        const isAlreadyThere = idsInPlaylist.has(item.id);
        return (
          <li key={item.id}>
            <label className="flex cursor-pointer items-center gap-3 rounded-xl border border-border bg-background/60 px-3 py-2">
              <input
                checked={isAlreadyThere || selectedIds.includes(item.id)}
                disabled={disabled || isAlreadyThere}
                onChange={() => onToggle(item.id)}
                type="checkbox"
              />
              <span className="min-w-0 flex-1">
                <span className="block truncate text-sm font-medium text-foreground">
                  {item.title}
                </span>
                <span className="block truncate text-xs text-muted-foreground">
                  {item.author} • {formatDurationTimestamp(item.durationSeconds)}
                  {isAlreadyThere ? " • já está na playlist" : ""}
                </span>
              </span>
            </label>
          </li>
        );
      })}
    </ul>
  );
}
