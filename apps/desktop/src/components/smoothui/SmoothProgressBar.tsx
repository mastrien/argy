import { mergeClassNames } from "@/lib/mergeClassNames";

export type SmoothProgressTone =
  | "brand"
  | "info"
  | "success"
  | "warning"
  | "destructive";

export interface SmoothProgressBarProps {
  value?: number;
  indeterminate?: boolean;
  tone?: SmoothProgressTone;
  label?: string;
  showPercentage?: boolean;
  className?: string;
}

const TONE_FILL_CLASS: Record<SmoothProgressTone, string> = {
  brand: "bg-brand",
  info: "bg-info",
  success: "bg-success",
  warning: "bg-warning",
  destructive: "bg-destructive",
};

export function clampProgressPercentage(value: number): number {
  if (!Number.isFinite(value)) {
    return 0;
  }
  return Math.min(100, Math.max(0, Math.round(value)));
}

export function SmoothProgressBar({
  value = 0,
  indeterminate = false,
  tone = "brand",
  label,
  showPercentage = false,
  className,
}: SmoothProgressBarProps) {
  const clampedValue = clampProgressPercentage(value);

  return (
    <div className={mergeClassNames("flex w-full flex-col gap-1.5", className)}>
      {label || showPercentage ? (
        <div className="flex items-center justify-between gap-2 text-xs">
          {label ? (
            <span className="truncate font-medium text-foreground">{label}</span>
          ) : (
            <span />
          )}
          {showPercentage && !indeterminate ? (
            <span className="font-mono text-muted-foreground">
              {clampedValue}%
            </span>
          ) : null}
        </div>
      ) : null}

      <div
        aria-label={label ?? "Progresso"}
        aria-valuemax={100}
        aria-valuemin={0}
        aria-valuenow={indeterminate ? undefined : clampedValue}
        className="relative h-2 w-full overflow-hidden rounded-full bg-secondary"
        role="progressbar"
      >
        {indeterminate ? (
          <div
            className={mergeClassNames(
              "h-full w-2/5 animate-pulse rounded-full",
              TONE_FILL_CLASS[tone],
            )}
          />
        ) : (
          <div
            className={mergeClassNames(
              "h-full rounded-full transition-[width] duration-200 ease-out motion-reduce:transition-none",
              TONE_FILL_CLASS[tone],
            )}
            style={{ width: `${clampedValue}%` }}
          />
        )}
      </div>
    </div>
  );
}
