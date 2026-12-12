import { invoke } from "@tauri-apps/api/core";
import type { PlaybackInteractionEvent } from "@/domain/playbackInteraction";
import type { PlaybackInteractionPort } from "@/services/playbackInteractionPort";
import { isTauriRuntimeAvailable } from "./tauriDesktopLibraryAdapter";

export class InMemoryPlaybackInteractionAdapter implements PlaybackInteractionPort {
  readonly events: PlaybackInteractionEvent[] = [];

  async recordEvent(event: PlaybackInteractionEvent): Promise<void> {
    this.events.push(event);
  }
}

export class TauriPlaybackInteractionAdapter implements PlaybackInteractionPort {
  async recordEvent(event: PlaybackInteractionEvent): Promise<void> {
    await invoke("record_playback_event", { event });
  }
}

export function createDefaultPlaybackInteractionPort(): PlaybackInteractionPort {
  return isTauriRuntimeAvailable()
    ? new TauriPlaybackInteractionAdapter()
    : new InMemoryPlaybackInteractionAdapter();
}
