import { useCallback, useEffect, useRef, useState } from "react";
import type { LibraryMediaItem } from "@/domain/mediaCategorization";
import type { PlaybackInteractionEvent } from "@/domain/playbackInteraction";
import { PlaybackInteractionRecorder } from "@/domain/playbackInteractionRecorder";
import type { PlaybackInteractionPort } from "@/services/playbackInteractionPort";

export interface UsePlaybackInteractionsOptions {
  port: PlaybackInteractionPort | undefined;
  track: LibraryMediaItem | undefined;
  isPlaying: boolean;
  currentSeconds: number;
}

export function usePlaybackInteractions({
  port,
  track,
  isPlaying,
  currentSeconds,
}: UsePlaybackInteractionsOptions): PlaybackInteractionRecorder {
  const portRef = useRef(port);
  portRef.current = port;
  const lastWriteRef = useRef(Promise.resolve());

  // Em série e sem atingir a reprodução: um evento perdido só vai para o log.
  const write = useCallback((event: PlaybackInteractionEvent) => {
    lastWriteRef.current = lastWriteRef.current
      .then(() => portRef.current?.recordEvent(event))
      .catch((error: unknown) => {
        console.warn("Evento de reprodução não gravado:", error);
      });
  }, []);
  const [recorder] = useState(() => new PlaybackInteractionRecorder(write));

  useEffect(() => {
    recorder.observe(isPlaying && track ? track : null);
  }, [recorder, track, isPlaying, currentSeconds]);

  return recorder;
}
