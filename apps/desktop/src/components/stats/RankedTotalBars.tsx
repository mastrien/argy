import { formatListeningDuration, type RankedTotal } from "@/domain/listeningStats";

export interface RankedTotalBarsProps {
  title: string;
  totals: readonly RankedTotal[];
}

export function RankedTotalBars({ title, totals }: RankedTotalBarsProps) {
  const peak = totals[0]?.listenedMs ?? 0;
  if (peak <= 0) {
    return null;
  }
  return (
    <section aria-label={title} className="flex flex-col gap-2">
      <h2 className="text-sm font-semibold text-foreground">{title}</h2>
      <ul className="flex flex-col gap-2">
        {totals.map((total, index) => (
          <li className="flex flex-col gap-1" key={`${index}-${total.label}`}>
            <div className="flex justify-between gap-3 text-xs">
              <span className="min-w-0 truncate text-foreground">
                {total.label}
                {total.detail ? (
                  <span className="text-muted-foreground"> • {total.detail}</span>
                ) : null}
              </span>
              <span className="shrink-0 text-muted-foreground">
                {formatListeningDuration(total.listenedMs)}
              </span>
            </div>
            <div
              aria-hidden="true"
              className="h-1.5 rounded-r-[4px] bg-brand"
              style={{ width: `${Math.max(1, (100 * total.listenedMs) / peak)}%` }}
            />
          </li>
        ))}
      </ul>
    </section>
  );
}
