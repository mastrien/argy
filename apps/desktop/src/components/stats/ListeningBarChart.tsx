import { useState } from "react";
import { type ChartBucket, formatListeningDuration } from "@/domain/listeningStats";

export interface ListeningBarChartProps {
  buckets: readonly ChartBucket[];
}

const MIN_BAR_PERCENT = 3;

export function ListeningBarChart({ buckets }: ListeningBarChartProps) {
  const [activeKey, setActiveKey] = useState<string | null>(null);
  const peak = Math.max(1, ...buckets.map((bucket) => bucket.listenedMs));
  const active = buckets.find((bucket) => bucket.key === activeKey);
  const peakBucket = buckets.find((bucket) => bucket.listenedMs === peak);

  return (
    <figure className="flex flex-col gap-2">
      <figcaption className="min-h-4 text-xs text-muted-foreground">
        {active
          ? `${active.description}: ${formatListeningDuration(active.listenedMs)}`
          : peakBucket
            ? `Maior: ${peakBucket.description}, ${formatListeningDuration(peak)}`
            : "Passe o mouse sobre uma barra"}
      </figcaption>
      <div aria-hidden="true" className="flex h-36 items-end gap-0.5">
        {buckets.map((bucket) => (
          <div
            className="flex h-full min-w-0 flex-1 flex-col justify-end"
            data-testid="listening-bar"
            key={bucket.key}
            onMouseEnter={() => setActiveKey(bucket.key)}
            onMouseLeave={() => setActiveKey(null)}
          >
            <div className="flex min-h-0 flex-1 items-end justify-center border-b border-border">
              {bucket.listenedMs > 0 ? (
                <div
                  className="w-full max-w-6 rounded-t-[4px] bg-brand"
                  style={{
                    height: `${Math.max(MIN_BAR_PERCENT, (100 * bucket.listenedMs) / peak)}%`,
                  }}
                />
              ) : null}
            </div>
            <span className="h-4 overflow-visible text-center text-[10px] whitespace-nowrap text-muted-foreground">
              {bucket.showsLabel ? bucket.label : ""}
            </span>
          </div>
        ))}
      </div>
      <table className="sr-only">
        <caption>Tempo ouvido por período</caption>
        <tbody>
          {buckets.map((bucket) => (
            <tr key={bucket.key}>
              <th scope="row">{bucket.description}</th>
              <td>{formatListeningDuration(bucket.listenedMs)}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </figure>
  );
}
