import '../media/media_item.dart';

typedef RandomSource = double Function();

/// Fila imutável: `orderIndices` aponta para `tracks` na ordem de reprodução
/// (natural ou embaralhada) e `activeOrderPosition` é o ponteiro nela.
final class PlaybackQueue {
  const PlaybackQueue({
    this.tracks = const [],
    this.orderIndices = const [],
    this.activeOrderPosition = -1,
    this.shuffleEnabled = false,
    this.activePlaylistId,
    this.activePlaylistName,
  });

  final List<MediaItem> tracks;
  final List<int> orderIndices;
  final int activeOrderPosition;
  final bool shuffleEnabled;
  final String? activePlaylistId;
  final String? activePlaylistName;

  bool get isEmpty => tracks.isEmpty;

  MediaItem? get currentTrack {
    if (activeOrderPosition < 0 || activeOrderPosition >= orderIndices.length) {
      return null;
    }
    return tracks[orderIndices[activeOrderPosition]];
  }

  List<MediaItem> get orderedTracks => [
    for (final index in orderIndices) tracks[index],
  ];

  bool get canStepBackward => activeOrderPosition > 0;

  bool get canStepForward =>
      activeOrderPosition >= 0 && activeOrderPosition < orderIndices.length - 1;

  PlaybackQueue copyWith({
    List<MediaItem>? tracks,
    List<int>? orderIndices,
    int? activeOrderPosition,
    bool? shuffleEnabled,
  }) => PlaybackQueue(
    tracks: tracks ?? this.tracks,
    orderIndices: orderIndices ?? this.orderIndices,
    activeOrderPosition: activeOrderPosition ?? this.activeOrderPosition,
    shuffleEnabled: shuffleEnabled ?? this.shuffleEnabled,
    activePlaylistId: activePlaylistId,
    activePlaylistName: activePlaylistName,
  );
}
