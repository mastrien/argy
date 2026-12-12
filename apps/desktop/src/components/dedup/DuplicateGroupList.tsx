import type { AudioDuplicateGroup } from "@/domain/audioDuplicates";
import { formatBytesCompact } from "@/domain/downloadJobModel";

export interface DuplicateGroupListProps {
  groups: readonly AudioDuplicateGroup[];
  keptByHash: Readonly<Record<string, string>>;
  onKeep: (audioHash: string, mediaId: string) => void;
}

export function DuplicateGroupList({ groups, keptByHash, onKeep }: DuplicateGroupListProps) {
  return (
    <ul className="flex max-h-96 flex-col gap-3 overflow-y-auto">
      {groups.map((group, index) => {
        const keptId = keptByHash[group.audioHash] ?? group.tracks[0]?.item.id;
        return (
          <li key={group.audioHash}>
            <fieldset className="rounded-xl border border-border bg-background/60 p-3">
              <legend className="px-1 text-xs font-medium text-foreground">
                Grupo {index + 1}: manter qual cópia?
              </legend>
              {group.tracks.map(({ item, sizeBytes }) => (
                <label className="flex cursor-pointer items-center gap-2 py-1" key={item.id}>
                  <input
                    checked={item.id === keptId}
                    name={`keep-${group.audioHash}`}
                    onChange={() => onKeep(group.audioHash, item.id)}
                    type="radio"
                  />
                  <span className="min-w-0 flex-1 truncate text-sm text-foreground">
                    {item.title}
                    <span className="text-muted-foreground"> • {item.author}</span>
                  </span>
                  <span className="shrink-0 text-xs text-muted-foreground">
                    {item.audioFormat.toUpperCase()} • {formatBytesCompact(sizeBytes)}
                  </span>
                </label>
              ))}
            </fieldset>
          </li>
        );
      })}
    </ul>
  );
}
