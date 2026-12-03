import '../domain/media/media_item.dart';
import '../domain/playback/playback_interaction_event.dart';
import '../domain/playback/playback_queue.dart';
import '../domain/playback/playback_queue_engine.dart';

abstract interface class PlaybackInteractionSink {
  void beginSession(MediaItem track);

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

extension PlaybackInteractionTransitions on PlaybackInteractionSink? {
  void recordSelectionSwitch({
    required MediaItem? previous,
    required int previousPosition,
    required PlaybackQueue previousQueue,
    required PlaybackQueue nextQueue,
  }) {
    final sink = this;
    if (sink == null) return;
    final next = nextQueue.currentTrack;
    if (previous != null && next != null && previous.id != next.id) {
      sink.onTrackEnded(
        track: previous,
        type: PlaybackInteractionType.switchedTrack,
        positionSeconds: previousPosition,
        queue: previousQueue,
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
    required MediaItem? previous,
    required int previousPosition,
    required PlaybackQueue previousQueue,
    required PlaybackQueue nextQueue,
  }) {
    final sink = this;
    if (sink == null) return;
    if (!isAutoAdvance && previous != null) {
      sink.onTrackEnded(
        track: previous,
        type: direction == QueueDirection.next
            ? PlaybackInteractionType.skippedNext
            : PlaybackInteractionType.skippedPrevious,
        positionSeconds: previousPosition,
        queue: previousQueue,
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
      sink.beginSession(next);
    }
  }

  void recordRemoval({
    required MediaItem track,
    required bool wasCurrent,
    required int previousPosition,
    required PlaybackQueue previousQueue,
    required PlaybackQueue nextQueue,
  }) {
    final sink = this;
    if (sink == null) return;
    sink.onTrackEnded(
      track: track,
      type: PlaybackInteractionType.removedFromQueue,
      positionSeconds: wasCurrent ? previousPosition : 0,
      queue: previousQueue,
      resetSession: wasCurrent,
    );
    if (!wasCurrent) return;
    final next = nextQueue.currentTrack;
    if (next != null) sink.beginSession(next);
  }
}
