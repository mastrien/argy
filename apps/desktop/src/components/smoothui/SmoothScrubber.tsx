import type { ChangeEvent } from "react";
import { formatDurationTimestamp } from "@/domain/formatDurationTimestamp";
import { mergeClassNames } from "@/lib/mergeClassNames";

export interface SmoothScrubberProps {
  currentSeconds: number;
  durationSeconds: number;
  onSeek: (nextSeconds: number) => void;
  disabled?: boolean;
  ariaLabel?: string;
  className?: string;
}

export function clampPlaybackPosition(
  currentSeconds: number,
  durationSeconds: number,
): number {
  if (!Number.isFinite(durationSeconds) || durationSeconds <= 0) {
    return 0;
  }
  if (!Number.isFinite(currentSeconds) || currentSeconds <= 0) {
    return 0;
  }
  return Math.min(durationSeconds, currentSeconds);
}

export function SmoothScrubber({
  currentSeconds,
  durationSeconds,
  onSeek,
  disabled = false,
  ariaLabel = "Progresso de reprodução",
  className,
}: SmoothScrubberProps) {
  const safeDuration =
    Number.isFinite(durationSeconds) && durationSeconds > 0
      ? durationSeconds
      : 0;
  const clampedCurrent = clampPlaybackPosition(currentSeconds, safeDuration);
  const ratioPercent =
    safeDuration > 0 ? Math.round((clampedCurrent / safeDuration) * 100) : 0;

  function handleRangeChange(event: ChangeEvent<HTMLInputElement>) {
    const nextValue = Number(event.target.value);
    if (Number.isFinite(nextValue)) {
      onSeek(clampPlaybackPosition(nextValue, safeDuration));
    }
  }

  return (
    <div className={mergeClassNames("flex w-full items-center gap-2.5", className)}>
      <span className="w-12 shrink-0 text-right font-mono text-[11px] text-muted-foreground">
        {formatDurationTimestamp(clampedCurrent)}
      </span>

      <div className="relative flex flex-1 items-center">
        <div className="pointer-events-none h-1.5 w-full overflow-hidden rounded-full bg-secondary">
          <div
            className="h-full rounded-full bg-brand transition-[width] duration-100 ease-out motion-reduce:transition-none"
            style={{ width: `${ratioPercent}%` }}
          />
        </div>
        <input
          aria-label={ariaLabel}
          className="absolute inset-0 h-4 w-full cursor-pointer opacity-0 disabled:cursor-not-allowed"
          disabled={disabled || safeDuration <= 0}
          max={safeDuration}
          min={0}
          onChange={handleRangeChange}
          step={1}
          type="range"
          value={clampedCurrent}
        />
      </div>

      <span className="w-12 shrink-0 font-mono text-[11px] text-muted-foreground">
        {formatDurationTimestamp(safeDuration)}
      </span>
    </div>
  );
}
