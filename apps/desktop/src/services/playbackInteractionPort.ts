import type { PlaybackInteractionEvent } from "@/domain/playbackInteraction";

export interface PlaybackInteractionPort {
  recordEvent(event: PlaybackInteractionEvent): Promise<void>;
}
