import 'dart:math';

import '../media/media_item.dart';
import 'playback_queue.dart';

PlaybackQueue startPlaybackQueue({
  required List<MediaItem> tracks,
  String? startTrackId,
  bool shuffleEnabled = false,
  String? activePlaylistId,
  String? activePlaylistName,
  RandomSource? randomSource,
}) {
  final unique = _deduplicate([
    for (final track in tracks)
      if (track.hasLocalAudio) track,
  ]);
  PlaybackQueue empty() => PlaybackQueue(
    shuffleEnabled: shuffleEnabled,
    activePlaylistId: activePlaylistId,
    activePlaylistName: activePlaylistName,
  );
  if (unique.isEmpty) return empty();
  final found = unique.indexWhere((track) => track.id == startTrackId);
  final startIndex = found >= 0 ? found : 0;
  return PlaybackQueue(
    tracks: unique,
    orderIndices: shuffleEnabled
        ? _shuffledWithPinnedFirst(
            unique.length,
            startIndex,
            randomSource ?? Random().nextDouble,
          )
        : List.generate(unique.length, (index) => index),
    activeOrderPosition: shuffleEnabled ? 0 : startIndex,
    shuffleEnabled: shuffleEnabled,
    activePlaylistId: activePlaylistId,
    activePlaylistName: activePlaylistName,
  );
}

enum QueuePlacement { next, end }

PlaybackQueue enqueueTrack(
  PlaybackQueue queue,
  MediaItem track,
  QueuePlacement placement,
) {
  if (!track.hasLocalAudio) return queue;
  if (queue.isEmpty) {
    return startPlaybackQueue(
      tracks: [track],
      startTrackId: track.id,
      shuffleEnabled: queue.shuffleEnabled,
    );
  }
  final existing = queue.tracks.indexWhere((item) => item.id == track.id);
  if (existing >= 0) return _moveExisting(queue, existing, placement);
  final newIndex = queue.tracks.length;
  final order = [...queue.orderIndices];
  if (placement == QueuePlacement.next && queue.activeOrderPosition >= 0) {
    order.insert(queue.activeOrderPosition + 1, newIndex);
  } else {
    order.add(newIndex);
  }
  return queue.copyWith(tracks: [...queue.tracks, track], orderIndices: order);
}

PlaybackQueue _moveExisting(
  PlaybackQueue queue,
  int existingIndex,
  QueuePlacement placement,
) {
  if (placement == QueuePlacement.end) return queue;
  final slot = queue.orderIndices.indexOf(existingIndex);
  if (slot == queue.activeOrderPosition || slot < 0) return queue;
  final activeIndex = queue.orderIndices[queue.activeOrderPosition];
  final order = queue.orderIndices.where((i) => i != existingIndex).toList();
  final activePosition = order.indexOf(activeIndex);
  order.insert(activePosition + 1, existingIndex);
  return queue.copyWith(
    orderIndices: order,
    activeOrderPosition: activePosition,
  );
}

PlaybackQueue removeTrackFromQueue(PlaybackQueue queue, String trackId) {
  final removedIndex = queue.tracks.indexWhere((track) => track.id == trackId);
  if (removedIndex < 0) return queue;
  final remaining = queue.tracks.where((track) => track.id != trackId).toList();
  if (remaining.isEmpty) {
    return PlaybackQueue(shuffleEnabled: queue.shuffleEnabled);
  }
  final activeId = queue.currentTrack?.id;
  final order = [
    for (final index in queue.orderIndices)
      if (index != removedIndex) index > removedIndex ? index - 1 : index,
  ];
  final survivingActive = activeId == null || activeId == trackId
      ? -1
      : order.indexOf(remaining.indexWhere((track) => track.id == activeId));
  final position = survivingActive >= 0
      ? survivingActive
      : queue.activeOrderPosition.clamp(0, order.length - 1);
  return queue.copyWith(
    tracks: remaining,
    orderIndices: order,
    activeOrderPosition: position,
  );
}

PlaybackQueue selectQueuedTrack(PlaybackQueue queue, String trackId) {
  final index = queue.tracks.indexWhere((track) => track.id == trackId);
  if (index < 0) return queue;
  final slot = queue.orderIndices.indexOf(index);
  return slot < 0 ? queue : queue.copyWith(activeOrderPosition: slot);
}

/// Ao ativar, a faixa em reprodução fica fixada na posição 0 e as demais são
/// embaralhadas; ao desativar, volta a ordem natural com o ponteiro na mesma
/// faixa.
PlaybackQueue toggleShuffle(
  PlaybackQueue queue,
  bool enabled, {
  RandomSource? randomSource,
}) {
  if (queue.isEmpty) return queue.copyWith(shuffleEnabled: enabled);
  final currentIndex = queue.activeOrderPosition >= 0
      ? queue.orderIndices[queue.activeOrderPosition]
      : 0;
  if (!enabled) {
    return queue.copyWith(
      orderIndices: List.generate(queue.tracks.length, (index) => index),
      activeOrderPosition: currentIndex,
      shuffleEnabled: false,
    );
  }
  return queue.copyWith(
    orderIndices: _shuffledWithPinnedFirst(
      queue.tracks.length,
      currentIndex,
      randomSource ?? Random().nextDouble,
    ),
    activeOrderPosition: 0,
    shuffleEnabled: true,
  );
}

enum QueueDirection { previous, next }

PlaybackQueue stepQueue(PlaybackQueue queue, QueueDirection direction) {
  if (queue.orderIndices.isEmpty || queue.activeOrderPosition < 0) return queue;
  final target = direction == QueueDirection.previous
      ? queue.activeOrderPosition - 1
      : queue.activeOrderPosition + 1;
  return queue.copyWith(
    activeOrderPosition: target.clamp(0, queue.orderIndices.length - 1),
  );
}

PlaybackQueue updateTrackInQueue(PlaybackQueue queue, MediaItem updated) {
  final index = queue.tracks.indexWhere((track) => track.id == updated.id);
  if (index < 0) return queue;
  final tracks = [...queue.tracks]..[index] = updated;
  return queue.copyWith(tracks: tracks);
}

List<MediaItem> _deduplicate(List<MediaItem> tracks) {
  final seen = <String>{};
  return [
    for (final track in tracks)
      if (seen.add(track.id)) track,
  ];
}

List<int> _shuffledWithPinnedFirst(
  int total,
  int pinnedIndex,
  RandomSource random,
) {
  final rest = [
    for (var index = 0; index < total; index++)
      if (index != pinnedIndex) index,
  ];
  for (var i = rest.length - 1; i > 0; i--) {
    final raw = random();
    final normalized = raw.isFinite ? raw.clamp(0.0, 0.999999) : 0.0;
    final swap = (normalized * (i + 1)).floor();
    final held = rest[i];
    rest[i] = rest[swap];
    rest[swap] = held;
  }
  return [pinnedIndex, ...rest];
}
