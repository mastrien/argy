import { Volume1, Volume2, VolumeX } from "lucide-react";
import type { ChangeEvent } from "react";
import { SmoothButton } from "@/components/smoothui/SmoothButton";
import { playerVolumePercent } from "@/domain/playerVolume";
import { mergeClassNames } from "@/lib/mergeClassNames";

export interface SmoothVolumeControlProps {
  volume: number;
  isMuted?: boolean;
  onChangeVolume: (nextVolume: number) => void;
  onToggleMute: () => void;
  disabled?: boolean;
  ariaLabel?: string;
  className?: string;
}

export function SmoothVolumeControl({
  volume,
  isMuted = false,
  onChangeVolume,
  onToggleMute,
  disabled = false,
  ariaLabel = "Volume",
  className,
}: SmoothVolumeControlProps) {
  const percent = playerVolumePercent(volume, isMuted);
  const effectiveMuted = isMuted || percent === 0;

  function handleRangeChange(event: ChangeEvent<HTMLInputElement>) {
    const nextPercent = Number(event.target.value);
    if (Number.isFinite(nextPercent)) {
      onChangeVolume(nextPercent / 100);
    }
  }

  return (
    <div
      className={mergeClassNames("flex items-center gap-1.5", className)}
    >
      <SmoothButton
        aria-label={effectiveMuted ? "Ativar som" : "Silenciar"}
        aria-pressed={effectiveMuted}
        disabled={disabled}
        onClick={onToggleMute}
        size="icon-sm"
        variant="ghost"
      >
        {effectiveMuted ? (
          <VolumeX className="size-4" data-volume-icon="muted" />
        ) : percent < 50 ? (
          <Volume1 className="size-4" data-volume-icon="low" />
        ) : (
          <Volume2 className="size-4" data-volume-icon="high" />
        )}
      </SmoothButton>

      <div className="relative flex h-4 w-20 items-center rounded-full focus-within:ring-2 focus-within:ring-ring focus-within:ring-offset-1">
        <div className="pointer-events-none h-1.5 w-full overflow-hidden rounded-full bg-secondary">
          <div
            className="h-full rounded-full bg-brand transition-[width] duration-100 ease-out motion-reduce:transition-none"
            style={{ width: `${percent}%` }}
          />
        </div>
        <input
          aria-label={ariaLabel}
          aria-valuetext={
            effectiveMuted ? "Silenciado (0%)" : `${percent}%`
          }
          className="absolute inset-0 h-full w-full cursor-pointer opacity-0 disabled:cursor-not-allowed"
          disabled={disabled}
          max={100}
          min={0}
          onChange={handleRangeChange}
          step={1}
          type="range"
          value={percent}
        />
      </div>

      <span className="w-8 shrink-0 text-right font-mono text-[11px] text-muted-foreground">
        {percent}%
      </span>
    </div>
  );
}
