import { useCallback, useRef, useState } from "react";
import type { LibraryMediaItem } from "@/domain/mediaCategorization";
import type { DesktopLibraryPort } from "@/services/desktopLibraryPort";

export interface UsePodcastPositionPersistenceOptions {
  libraryPort: DesktopLibraryPort;
  onItemPositionPersisted?: (updatedItem: LibraryMediaItem) => void;
  onTrackSaved?: (saved: LibraryMediaItem) => void;
  onExternalError?: (message: string) => void;
}

export function usePodcastPositionPersistence({
  libraryPort,
  onItemPositionPersisted,
  onTrackSaved,
  onExternalError,
}: UsePodcastPositionPersistenceOptions) {
  const [playbackError, setPlaybackError] = useState<string | null>(null);
  const lastPersistedBucketRef = useRef<{ mediaId: string; second: number }>({
    mediaId: "",
    second: -1,
  });

  const clearPlaybackError = useCallback(() => {
    setPlaybackError(null);
  }, []);

  const markPersistedBaseline = useCallback((mediaId: string, second: number) => {
    lastPersistedBucketRef.current = { mediaId, second };
  }, []);

  const shouldAutoPersistPosition = useCallback(
    (mediaId: string, positionSeconds: number) =>
      lastPersistedBucketRef.current.mediaId !== mediaId ||
      Math.abs(positionSeconds - lastPersistedBucketRef.current.second) >= 5,
    [],
  );

  const persistPosition = useCallback(
    async (track: LibraryMediaItem | undefined, positionSeconds: number) => {
      if (!track || track.category !== "podcast") {
        return;
      }
      const rounded = Math.max(0, Math.floor(positionSeconds));
      try {
        const saved = await libraryPort.saveMediaPlaybackPosition(
          track.id,
          rounded,
        );
        lastPersistedBucketRef.current = {
          mediaId: saved.id,
          second: saved.lastPositionSeconds,
        };
        onTrackSaved?.(saved);
        onItemPositionPersisted?.(saved);
      } catch (err) {
        const message =
          err instanceof Error
            ? err.message
            : "Falha ao salvar posição do podcast.";
        setPlaybackError(message);
        onExternalError?.(message);
      }
    },
    [libraryPort, onExternalError, onItemPositionPersisted, onTrackSaved],
  );

  return {
    playbackError,
    setPlaybackError,
    clearPlaybackError,
    markPersistedBaseline,
    shouldAutoPersistPosition,
    persistPosition,
  };
}
