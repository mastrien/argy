import { Disc3, Gauge, Mic, Pause, Play, RotateCcw, RotateCw, Shuffle } from "lucide-react";
import { SmoothBadge } from "@/components/smoothui/SmoothBadge";
import { SmoothButton } from "@/components/smoothui/SmoothButton";
import { SmoothScrubber } from "@/components/smoothui/SmoothScrubber";

export interface PreviewPlayerTrack {
  title: string;
  author: string;
  category: "music" | "podcast";
  currentSeconds: number;
  durationSeconds: number;
  isPlaying: boolean;
  playbackRate?: number;
  shuffleEnabled?: boolean;
}

export interface DesktopPlayerDockPreviewProps {
  track?: PreviewPlayerTrack;
  onTogglePlay?: () => void;
  onSeek?: (nextSeconds: number) => void;
}

export function DesktopPlayerDockPreview({
  track,
  onTogglePlay,
  onSeek,
}: DesktopPlayerDockPreviewProps) {
  if (!track) {
    return (
      <footer className="flex items-center justify-between gap-4 border-t border-border bg-card/85 px-5 py-3">
        <p className="text-xs text-muted-foreground">
          Nenhuma faixa em reprodução. Selecione uma música ou podcast da biblioteca.
        </p>
        <SmoothBadge variant="outline">Player pronto</SmoothBadge>
      </footer>
    );
  }

  return (
    <footer className="flex flex-wrap items-center justify-between gap-4 border-t border-border bg-card/90 px-5 py-3">
      <div className="flex min-w-52 items-center gap-3">
        <span className="flex size-10 shrink-0 items-center justify-center rounded-xl bg-brand/15 text-brand">
          {track.category === "podcast" ? (
            <Mic className="size-4" />
          ) : (
            <Disc3 className="size-4" />
          )}
        </span>
        <div className="min-w-0">
          <p className="truncate text-sm font-medium text-foreground">
            {track.title}
          </p>
          <p className="truncate text-xs text-muted-foreground">
            {track.author}
          </p>
        </div>
      </div>

      <div className="flex min-w-64 flex-1 items-center gap-3">
        <SmoothButton
          aria-label={track.isPlaying ? "Pausar reprodução" : "Retomar reprodução"}
          color="accent"
          onClick={onTogglePlay}
          shape="pill"
          size="icon-sm"
          variant="candy"
        >
          {track.isPlaying ? <Pause /> : <Play />}
        </SmoothButton>
        <SmoothScrubber
          currentSeconds={track.currentSeconds}
          durationSeconds={track.durationSeconds}
          onSeek={(nextSeconds) => onSeek?.(nextSeconds)}
        />
      </div>

      <div className="flex items-center gap-1.5">
        {track.category === "podcast" ? (
          <>
            <SmoothBadge variant="outline">
              <RotateCcw />
              -15s
            </SmoothBadge>
            <SmoothBadge variant="outline">
              <RotateCw />
              +30s
            </SmoothBadge>
            <SmoothBadge variant="secondary">
              <Gauge />
              {track.playbackRate ?? 1.5}x
            </SmoothBadge>
          </>
        ) : (
          <SmoothBadge variant={track.shuffleEnabled ? "success" : "outline"}>
            <Shuffle />
            {track.shuffleEnabled ? "Aleatório ativo" : "Ordem normal"}
          </SmoothBadge>
        )}
      </div>
    </footer>
  );
}
