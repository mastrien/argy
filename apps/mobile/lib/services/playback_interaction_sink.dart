import '../domain/media/media_item.dart';
import '../domain/playback/playback_interaction_event.dart';
import '../domain/playback/playback_queue.dart';
import '../domain/playback/playback_queue_engine.dart';

abstract interface class PlaybackInteractionSink {
  void beginSession(MediaItem track, {String? previousMediaId});

  void onTrackStarted({
    required MediaItem track,
    required PlaybackInteractionType type,
    required PlaybackQueue queue,
    String? previousMediaId,
  });

  void onTrackQueued({
    required MediaItem track,
    required QueuePlacement placement,
    required PlaybackQueue queue,
  });

  void onTrackEnded({
    required MediaItem track,
    required PlaybackInteractionType type,
    required int positionSeconds,
    required PlaybackQueue queue,
    bool resetSession = true,
  });
}

typedef PlaybackSnapshot = ({
  MediaItem? track,
  bool completed,
  int positionSeconds,
  PlaybackQueue queue,
});

extension PlaybackInteractionTransitions on PlaybackInteractionSink? {
  void recordSelectionSwitch({
    required PlaybackSnapshot before,
    required PlaybackQueue nextQueue,
  }) {
    final sink = this;
    if (sink == null) return;
    final previous = before.track;
    final next = nextQueue.currentTrack;
    if (previous != null &&
        !before.completed &&
        next != null &&
        previous.id != next.id) {
      sink.onTrackEnded(
        track: previous,
        type: PlaybackInteractionType.switchedTrack,
        positionSeconds: before.positionSeconds,
        queue: before.queue,
      );
    }
    if (next != null) {
      sink.onTrackStarted(
        track: next,
        type: PlaybackInteractionType.userStarted,
        queue: nextQueue,
        previousMediaId: previous?.id,
      );
    }
  }

  void recordStep({
    required QueueDirection direction,
    required bool isAutoAdvance,
    required PlaybackSnapshot before,
    required PlaybackQueue nextQueue,
  }) {
    final sink = this;
    if (sink == null) return;
    final previous = before.track;
    if (!isAutoAdvance && previous != null && !before.completed) {
      sink.onTrackEnded(
        track: previous,
        type: direction == QueueDirection.next
            ? PlaybackInteractionType.skippedNext
            : PlaybackInteractionType.skippedPrevious,
        positionSeconds: before.positionSeconds,
        queue: before.queue,
      );
    }
    final next = nextQueue.currentTrack;
    if (next == null) return;
    if (isAutoAdvance) {
      sink.onTrackStarted(
        track: next,
        type: PlaybackInteractionType.autoAdvanced,
        queue: nextQueue,
        previousMediaId: previous?.id,
      );
    } else {
      sink.beginSession(next, previousMediaId: previous?.id);
    }
  }

  void recordRemoval({
    required MediaItem track,
    required bool wasInQueue,
    required bool wasCurrent,
    required PlaybackSnapshot before,
    required PlaybackQueue nextQueue,
  }) {
    final sink = this;
    if (sink == null || !wasInQueue) return;
    final reset = wasCurrent && !before.completed;
    sink.onTrackEnded(
      track: track,
      type: PlaybackInteractionType.removedFromQueue,
      positionSeconds: reset ? before.positionSeconds : 0,
      queue: before.queue,
      resetSession: reset,
    );
    if (!wasCurrent) return;
    final next = nextQueue.currentTrack;
    if (next != null) sink.beginSession(next, previousMediaId: track.id);
  }

  void recordCompleted({
    required MediaItem track,
    required int positionSeconds,
    required PlaybackQueue queue,
  }) => this?.onTrackEnded(
    track: track,
    type: PlaybackInteractionType.completed,
    positionSeconds: positionSeconds,
    queue: queue,
  );

  void recordQueued({
    required MediaItem track,
    required QueuePlacement placement,
    required PlaybackQueue queue,
    required bool startSession,
  }) {
    final sink = this;
    if (sink == null) return;
    sink.onTrackQueued(track: track, placement: placement, queue: queue);
    if (startSession) sink.beginSession(track);
  }
}
