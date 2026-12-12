import { LISTENING_MAX_GAP_MS } from "./listeningTimeAccumulator";
import type { LibraryMediaItem } from "./mediaCategorization";
import {
  computePlaybackCompletionRatio,
  type PlaybackInteractionEvent,
  type PlaybackInteractionType,
} from "./playbackInteraction";
import { getCurrentQueuedTrack, type PlaybackQueueState } from "./playbackQueueEngine";

export interface PlaybackMoment {
  track: LibraryMediaItem | undefined;
  positionSeconds: number;
  queue: PlaybackQueueState;
}

interface EventDetails {
  positionSeconds?: number;
  listenedMs?: number;
  completionRatio?: number;
  previousMediaId: string | null;
}

/**
 * Uma sessão é o tempo de uma faixa como atual. Os métodos traduzem as ações do
 * player nos eventos que o mobile registra.
 */
export class PlaybackInteractionRecorder {
  private activeId: string | null = null;
  private lastId: string | null = null;
  private previousId: string | null = null;
  private completedId: string | null = null;
  private lastTickMs: number | null = null;
  private listenedMs = 0;

  constructor(
    private readonly emit: (event: PlaybackInteractionEvent) => void,
    private readonly clock: () => number = Date.now,
  ) {}

  /** `playing` é a faixa tocando agora; soma o tempo de relógio ouvido. */
  observe(playing: LibraryMediaItem | null): void {
    const now = this.clock();
    this.accumulate(now);
    if (playing && playing.id !== this.activeId) {
      this.activeId = playing.id;
      this.listenedMs = 0;
    }
    this.lastTickMs = playing ? now : null;
  }

  /** Faixa escolhida pelo usuário, na biblioteca, na playlist ou na fila. */
  selected(before: PlaybackMoment, nextQueue: PlaybackQueueState): void {
    const next = getCurrentQueuedTrack(nextQueue);
    if (!next) {
      return;
    }
    if (before.track && before.track.id !== next.id) {
      this.endUnfinished("switched_track", before);
    }
    this.start(next, "user_started", nextQueue, before.track?.id);
  }

  /** Avançar ou voltar pelos botões. */
  stepped(
    direction: "previous" | "next",
    before: PlaybackMoment,
    nextQueue: PlaybackQueueState,
  ): void {
    this.endUnfinished(direction === "next" ? "skipped_next" : "skipped_previous", before);
    const next = getCurrentQueuedTrack(nextQueue);
    if (next) {
      this.beginSession(next, before.track?.id);
    }
  }

  /** A faixa chegou ao fim; `next` é a fila já avançada, se houver avanço. */
  finished(before: PlaybackMoment, next: PlaybackQueueState | null): void {
    const track = before.track;
    if (!track || this.completedId === track.id) {
      return;
    }
    this.end(track, "completed", before);
    this.completedId = track.id;
    const following = next ? getCurrentQueuedTrack(next) : undefined;
    if (next && following) {
      this.start(following, "auto_advanced", next, track.id);
    }
  }

  queued(
    track: LibraryMediaItem,
    placement: "next" | "end",
    queue: PlaybackQueueState,
    startsSession: boolean,
  ): void {
    const type = placement === "next" ? "queued_play_next" : "queued_end";
    this.record(track, type, queue, { previousMediaId: this.activeId ?? this.lastId });
    if (startsSession) {
      this.beginSession(track);
    }
  }

  removed(
    track: LibraryMediaItem,
    before: PlaybackMoment,
    nextQueue: PlaybackQueueState,
  ): void {
    if (!before.queue.tracks.some((queued) => queued.id === track.id)) {
      return;
    }
    const isCurrent = before.track?.id === track.id;
    if (isCurrent && this.completedId !== track.id) {
      this.end(track, "removed_from_queue", before);
    } else {
      // Uma faixa nunca é anterior a si mesma (ex.: removida depois de terminar).
      const context = this.activeId ?? this.lastId;
      const previousMediaId = context === track.id ? this.previousOf(track) : context;
      this.record(track, "removed_from_queue", before.queue, { previousMediaId });
    }
    const next = getCurrentQueuedTrack(nextQueue);
    if (isCurrent && next) {
      this.beginSession(next, track.id);
    }
  }

  /** Tocar de novo uma faixa que já tinha terminado abre outra sessão. */
  resumed(track: LibraryMediaItem): void {
    if (this.completedId === track.id) {
      this.beginSession(track);
    }
  }

  private previousOf(track: LibraryMediaItem): string | null {
    return this.previousId === track.id ? null : this.previousId;
  }

  private beginSession(track: LibraryMediaItem, previousMediaId?: string): void {
    const candidate = previousMediaId ?? this.activeId ?? this.lastId;
    if (candidate !== track.id) {
      this.previousId = candidate;
    } else if (this.previousId === track.id) {
      this.previousId = null;
    }
    this.activeId = track.id;
    this.lastId = track.id;
    this.completedId = null;
    this.listenedMs = 0;
    this.lastTickMs = null;
  }

  private start(
    track: LibraryMediaItem,
    type: PlaybackInteractionType,
    queue: PlaybackQueueState,
    previousMediaId?: string,
  ): void {
    this.beginSession(track, previousMediaId);
    this.record(track, type, queue, { previousMediaId: this.previousId });
  }

  private endUnfinished(type: PlaybackInteractionType, before: PlaybackMoment): void {
    if (before.track && this.completedId !== before.track.id) {
      this.end(before.track, type, before);
    }
  }

  private end(
    track: LibraryMediaItem,
    type: PlaybackInteractionType,
    moment: PlaybackMoment,
  ): void {
    const isActive = this.activeId === track.id;
    if (isActive) {
      this.accumulate(this.clock());
    }
    this.record(track, type, moment.queue, {
      positionSeconds: moment.positionSeconds,
      listenedMs: isActive ? Math.round(this.listenedMs) : 0,
      completionRatio: computePlaybackCompletionRatio(track, moment.positionSeconds),
      previousMediaId: this.previousOf(track),
    });
    this.activeId = null;
    this.lastTickMs = null;
    this.listenedMs = 0;
    this.lastId = track.id;
  }

  private accumulate(now: number): void {
    if (this.activeId === null || this.lastTickMs === null) {
      return;
    }
    const elapsed = now - this.lastTickMs;
    this.lastTickMs = now;
    if (elapsed > 0 && elapsed <= LISTENING_MAX_GAP_MS) {
      this.listenedMs += elapsed;
    }
  }

  private record(
    track: LibraryMediaItem,
    eventType: PlaybackInteractionType,
    queue: PlaybackQueueState,
    details: EventDetails,
  ): void {
    const now = this.clock();
    const local = new Date(now);
    this.emit({
      occurredAtEpochMs: now,
      localHour: local.getHours(),
      localWeekday: local.getDay() || 7,
      eventType,
      mediaId: track.id,
      title: track.title,
      author: track.author,
      sourceProvider: track.sourceProvider,
      category: track.category,
      durationSeconds: track.durationSeconds,
      positionSeconds: Math.max(0, Math.floor(details.positionSeconds ?? 0)),
      listenedMs: details.listenedMs ?? 0,
      completionRatio: details.completionRatio ?? 0,
      shuffleEnabled: queue.shuffleEnabled,
      playlistId: queue.activePlaylistId,
      playlistName: queue.activePlaylistName,
      previousMediaId: details.previousMediaId,
    });
  }
}
