import {
  ListMusic,
  Pause,
  Play,
  RotateCcw,
  RotateCw,
  Shuffle,
  SkipBack,
  SkipForward,
} from "lucide-react";
import { useEffect, useRef } from "react";
import { MediaCoverThumbnail } from "@/components/library/MediaCoverThumbnail";
import { SmoothBadge } from "@/components/smoothui/SmoothBadge";
import { SmoothButton } from "@/components/smoothui/SmoothButton";
import { SmoothScrubber } from "@/components/smoothui/SmoothScrubber";
import { SmoothVolumeControl } from "@/components/smoothui/SmoothVolumeControl";
import { formatDurationTimestamp } from "@/domain/formatDurationTimestamp";
import type { MediaCategory } from "@/domain/mediaCategorization";
import { clampPlayerVolume, DEFAULT_PLAYER_VOLUME } from "@/domain/playerVolume";
import {
  PODCAST_PLAYBACK_RATES,
  type PodcastPlaybackRate,
} from "@/domain/playbackQueueEngine";

export interface PreviewPlayerTrack {
  mediaId?: string;
  title: string;
  author: string;
  category: MediaCategory;
  coverArtPath?: string | null;
  currentSeconds: number;
  durationSeconds: number;
  /** Início definido pelo usuário: o áudio nunca toca antes dele. */
  startSeconds?: number;
  isPlaying: boolean;
  playbackRate?: PodcastPlaybackRate;
  shuffleEnabled?: boolean;
  playableSrc?: string | null;
  canPrevious?: boolean;
  canNext?: boolean;
  queueCount?: number;
  activePlaylistName?: string | null;
}

export interface DesktopPlayerDockPreviewProps {
  track?: PreviewPlayerTrack;
  isQueueOpen?: boolean;
  volume?: number;
  isMuted?: boolean;
  onTogglePlay: () => void;
  onSeek: (nextSeconds: number) => void;
  onChangeVolume?: (nextVolume: number) => void;
  onToggleMute?: () => void;
  onPrevious?: () => void;
  onNext?: () => void;
  onToggleShuffle?: () => void;
  onChangePlaybackRate?: (rate: PodcastPlaybackRate) => void;
  onSkipSeconds?: (deltaSeconds: number) => void;
  onToggleQueueDrawer?: () => void;
  onAudioTimeUpdate?: (seconds: number) => void;
  onAudioEnded?: () => void;
  onAudioLoadedMetadata?: (durationSeconds: number) => void;
  onAudioError?: (message: string) => void;
}

export function DesktopPlayerDockPreview({
  track,
  isQueueOpen = false,
  volume = DEFAULT_PLAYER_VOLUME,
  isMuted = false,
  onTogglePlay,
  onSeek,
  onChangeVolume,
  onToggleMute,
  onPrevious,
  onNext,
  onToggleShuffle,
  onChangePlaybackRate,
  onSkipSeconds,
  onToggleQueueDrawer,
  onAudioTimeUpdate,
  onAudioEnded,
  onAudioLoadedMetadata,
  onAudioError,
}: DesktopPlayerDockPreviewProps) {
  const audioRef = useRef<HTMLAudioElement | null>(null);
  const currentRate: PodcastPlaybackRate = track?.playbackRate ?? 1;
  const playableSrc = track?.playableSrc ?? undefined;
  const hasTrack = track !== undefined;
  const mediaId = track?.mediaId;
  const trackCategory = track?.category;
  const currentSeconds = track?.currentSeconds ?? 0;
  const isPlaying = track?.isPlaying ?? false;
  const startSeconds = track?.startSeconds ?? 0;
  const clampedVolume = clampPlayerVolume(volume);
  const effectiveMuted = isMuted || clampedVolume === 0;
  const effectiveAudioVolume = effectiveMuted ? 0 : clampedVolume;
  // Editar as tags regrava o arquivo: o elemento é recriado para recarregá-lo.
  const audioRevision = JSON.stringify([playableSrc, track?.title, track?.author]);

  useEffect(() => {
    const audio = audioRef.current;
    if (!audio) {
      return;
    }
    audio.volume = effectiveAudioVolume;
    audio.muted = effectiveMuted;
  }, [effectiveAudioVolume, effectiveMuted, playableSrc, mediaId, audioRevision]);

  useEffect(() => {
    const audio = audioRef.current;
    if (!audio) {
      return;
    }
    audio.playbackRate = trackCategory === "podcast" ? currentRate : 1;
  }, [currentRate, trackCategory, playableSrc, mediaId, audioRevision]);

  useEffect(() => {
    const audio = audioRef.current;
    if (!audio || !playableSrc || !hasTrack) {
      return;
    }
    if (Math.abs(audio.currentTime - currentSeconds) > 1.5) {
      audio.currentTime = currentSeconds;
    }
  }, [hasTrack, playableSrc, currentSeconds, mediaId]);

  useEffect(() => {
    const audio = audioRef.current;
    if (!audio || !playableSrc || !hasTrack) {
      return;
    }
    if (isPlaying) {
      const result = audio.play();
      if (result && typeof result.catch === "function") {
        result.catch(() => {
          onAudioError?.("Não foi possível iniciar a reprodução do arquivo local.");
        });
      }
    } else {
      audio.pause();
    }
  }, [hasTrack, playableSrc, isPlaying, mediaId, onAudioError, audioRevision]);

  return (
    <footer className="shrink-0 border-t border-border bg-card/95 px-4 py-3 backdrop-blur">
      {playableSrc ? (
        <audio
          key={audioRevision}
          onEnded={() => onAudioEnded?.()}
          onError={() =>
            onAudioError?.("Falha ao carregar o arquivo de áudio no player local.")
          }
          onLoadedMetadata={(event) => {
            event.currentTarget.volume = effectiveAudioVolume;
            event.currentTarget.muted = effectiveMuted;
            event.currentTarget.playbackRate =
              trackCategory === "podcast" ? currentRate : 1;
            if (
              hasTrack &&
              (Math.abs(event.currentTarget.currentTime - currentSeconds) > 1 ||
                event.currentTarget.currentTime < startSeconds)
            ) {
              event.currentTarget.currentTime = currentSeconds;
            }
            onAudioLoadedMetadata?.(event.currentTarget.duration);
          }}
          onTimeUpdate={(event) => {
            // O próprio player volta ao início quando a faixa reinicia sozinha.
            if (event.currentTarget.currentTime < startSeconds) {
              event.currentTarget.currentTime = startSeconds;
            }
            onAudioTimeUpdate?.(event.currentTarget.currentTime);
          }}
          preload="metadata"
          ref={audioRef}
          src={playableSrc}
        />
      ) : null}

      <div className="mx-auto flex max-w-6xl flex-col gap-3 md:flex-row md:items-center">
        <div className="flex min-w-0 items-center gap-3 md:w-72">
          <MediaCoverThumbnail
            category={track?.category ?? "music"}
            coverArtPath={track?.coverArtPath}
            size="md"
            title={track?.title ?? "Argy"}
          />
          <div className="min-w-0">
            <p className="truncate text-sm font-medium text-foreground">
              {track ? track.title : "Nenhum áudio em reprodução"}
            </p>
            <div className="flex flex-wrap items-center gap-1.5 text-xs text-muted-foreground">
              <span className="truncate">
                {track ? track.author : "Selecione uma música ou podcast"}
              </span>
              {track?.category === "podcast" && track.currentSeconds > 0 ? (
                <SmoothBadge size="sm" variant="outline">
                  Em {formatDurationTimestamp(track.currentSeconds)}
                </SmoothBadge>
              ) : null}
              {track?.activePlaylistName ? (
                <SmoothBadge size="sm" variant="secondary">
                  {track.activePlaylistName}
                </SmoothBadge>
              ) : null}
            </div>
          </div>
        </div>

        <div className="flex flex-1 flex-col gap-1.5">
          <div className="flex flex-wrap items-center justify-center gap-1.5">
            {track?.category === "podcast" ? (
              <>
                <SmoothButton
                  aria-label="Voltar 30 segundos"
                  disabled={!track}
                  onClick={() => onSkipSeconds?.(-30)}
                  prefix={<RotateCcw />}
                  size="xs"
                  variant="ghost"
                >
                  -30s
                </SmoothButton>
                <SmoothButton
                  aria-label="Voltar 15 segundos"
                  disabled={!track}
                  onClick={() => onSkipSeconds?.(-15)}
                  prefix={<RotateCcw />}
                  size="xs"
                  variant="ghost"
                >
                  -15s
                </SmoothButton>
              </>
            ) : null}

            <SmoothButton
              aria-label="Faixa anterior"
              disabled={!track?.canPrevious}
              onClick={() => onPrevious?.()}
              size="icon-sm"
              variant="ghost"
            >
              <SkipBack className="size-4" />
            </SmoothButton>

            <SmoothButton
              aria-label={
                track?.isPlaying ? "Pausar reprodução" : "Retomar reprodução"
              }
              color="accent"
              disabled={!track}
              onClick={onTogglePlay}
              shape="pill"
              size="icon"
              variant="candy"
            >
              {track?.isPlaying ? (
                <Pause className="size-4" />
              ) : (
                <Play className="size-4" />
              )}
            </SmoothButton>

            <SmoothButton
              aria-label="Próxima faixa"
              disabled={!track?.canNext}
              onClick={() => onNext?.()}
              size="icon-sm"
              variant="ghost"
            >
              <SkipForward className="size-4" />
            </SmoothButton>

            {track?.category === "podcast" ? (
              <>
                <SmoothButton
                  aria-label="Avançar 15 segundos"
                  disabled={!track}
                  onClick={() => onSkipSeconds?.(15)}
                  size="xs"
                  suffix={<RotateCw />}
                  variant="ghost"
                >
                  +15s
                </SmoothButton>
                <SmoothButton
                  aria-label="Avançar 30 segundos"
                  disabled={!track}
                  onClick={() => onSkipSeconds?.(30)}
                  size="xs"
                  suffix={<RotateCw />}
                  variant="ghost"
                >
                  +30s
                </SmoothButton>
              </>
            ) : null}
          </div>

          <SmoothScrubber
            currentSeconds={track?.currentSeconds ?? 0}
            disabled={!track}
            durationSeconds={track?.durationSeconds ?? 0}
            onSeek={onSeek}
          />
        </div>

        <div className="flex flex-wrap items-center justify-end gap-1.5 md:min-w-60">
          {track?.category === "podcast" ? (
            <div
              aria-label="Velocidade de reprodução"
              className="flex items-center gap-0.5 rounded-lg border border-border bg-background/70 p-0.5"
              role="group"
            >
              {PODCAST_PLAYBACK_RATES.map((rate) => {
                const isSelected = currentRate === rate;
                return (
                  <button
                    aria-label={`Velocidade ${rate}x`}
                    aria-pressed={isSelected}
                    className={`rounded-md px-2 py-1 text-[11px] font-semibold transition-colors ${
                      isSelected
                        ? "bg-brand text-on-brand"
                        : "text-muted-foreground hover:bg-muted hover:text-foreground"
                    }`}
                    key={rate}
                    onClick={() => onChangePlaybackRate?.(rate)}
                    type="button"
                  >
                    {rate}x
                  </button>
                );
              })}
            </div>
          ) : null}

          {track?.category === "music" ? (
            <SmoothButton
              aria-label="Alternar modo aleatório"
              aria-pressed={Boolean(track.shuffleEnabled)}
              onClick={() => onToggleShuffle?.()}
              prefix={<Shuffle />}
              size="xs"
              variant={track.shuffleEnabled ? "soft" : "ghost"}
            >
              Aleatório
            </SmoothButton>
          ) : null}

          <SmoothVolumeControl
            isMuted={effectiveMuted}
            onChangeVolume={(next) => onChangeVolume?.(next)}
            onToggleMute={() => onToggleMute?.()}
            volume={clampedVolume}
          />

          {onToggleQueueDrawer ? (
            <SmoothButton
              aria-expanded={isQueueOpen}
              aria-label="Abrir fila de reprodução"
              onClick={onToggleQueueDrawer}
              prefix={<ListMusic />}
              size="xs"
              variant={isQueueOpen ? "soft" : "outline"}
            >
              Fila ({track?.queueCount ?? 0})
            </SmoothButton>
          ) : null}
        </div>
      </div>
    </footer>
  );
}
