import type { AudioDuplicateGroup } from "@/domain/audioDuplicates";
import { formatBytesCompact } from "@/domain/downloadJobModel";

export interface DuplicateGroupListProps {
  groups: readonly AudioDuplicateGroup[];
  keptBySourceKey: Readonly<Record<string, string>>;
  onKeep: (sourceKey: string, mediaId: string) => void;
}

export function DuplicateGroupList({
  groups,
  keptBySourceKey,
  onKeep,
}: DuplicateGroupListProps) {
  return (
    <ul className="flex max-h-96 flex-col gap-3 overflow-y-auto">
      {groups.map((group, index) => {
        const keptId = keptBySourceKey[group.sourceKey] ?? group.tracks[0]?.item.id;
        return (
          <li key={group.sourceKey}>
            <fieldset className="rounded-xl border border-border bg-background/60 p-3">
              <legend className="px-1 text-xs font-medium text-foreground">
                Grupo {index + 1}: manter qual cópia?
              </legend>
              {group.tracks.map(({ item, sizeBytes }) => (
                <label className="flex cursor-pointer items-center gap-2 py-1" key={item.id}>
                  <input
                    checked={item.id === keptId}
                    name={`keep-${group.sourceKey}`}
                    onChange={() => onKeep(group.sourceKey, item.id)}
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
