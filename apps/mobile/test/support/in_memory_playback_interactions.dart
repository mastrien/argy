import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/playback/playback_interaction_event.dart';
import 'package:argy/services/playback_interaction_port.dart';

class InMemoryPlaybackInteractions implements PlaybackInteractionPort {
  final List<PlaybackInteractionEvent> events = [];
  bool failsOnWrite = false;
  int _nextId = 0;

  @override
  Future<void> recordEvent(PlaybackInteractionEvent event) async {
    if (failsOnWrite) throw const ArgyPersistenceError('banco indisponível');
    events.add(
      PlaybackInteractionEvent(
        id: ++_nextId,
        occurredAtEpochMs: event.occurredAtEpochMs,
        localHour: event.localHour,
        localWeekday: event.localWeekday,
        eventType: event.eventType,
        mediaId: event.mediaId,
        title: event.title,
        author: event.author,
        sourceProvider: event.sourceProvider,
        category: event.category,
        durationSeconds: event.durationSeconds,
        positionSeconds: event.positionSeconds,
        listenedMs: event.listenedMs,
        completionRatio: event.completionRatio,
        shuffleEnabled: event.shuffleEnabled,
        playlistId: event.playlistId,
        playlistName: event.playlistName,
        previousMediaId: event.previousMediaId,
      ),
    );
  }

  @override
  Future<List<PlaybackInteractionEvent>> listEvents({
    int? sinceEpochMs,
    int? limit,
  }) async {
    var filtered = [
      for (final event in events.reversed)
        if (sinceEpochMs == null || event.occurredAtEpochMs >= sinceEpochMs)
          event,
    ];
    filtered.sort((a, b) {
      final byTime = b.occurredAtEpochMs.compareTo(a.occurredAtEpochMs);
      if (byTime != 0) return byTime;
      return (b.id ?? 0).compareTo(a.id ?? 0);
    });
    if (limit != null && limit > 0 && filtered.length > limit) {
      filtered = filtered.sublist(0, limit);
    }
    return filtered;
  }

  @override
  Future<int> countEvents() async => events.length;
}
