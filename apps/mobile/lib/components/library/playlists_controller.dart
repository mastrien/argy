import 'package:flutter/foundation.dart';

import '../../domain/argy_error.dart';
import '../../domain/media/media_item.dart';
import '../../domain/media/playlist_summary.dart';
import '../../services/playlist_library_port.dart';
import '../shared/dispose_safe_notifier.dart';

typedef PlaylistIdFactory = String Function();
typedef EpochMsClock = int Function();

String newPlaylistIdFromClock() =>
    'playlist-${DateTime.now().microsecondsSinceEpoch}';

int currentEpochMs() => DateTime.now().millisecondsSinceEpoch;

class PlaylistsController extends ChangeNotifier with DisposeSafeNotifier {
  PlaylistsController(
    this._playlists, {
    this._newId = newPlaylistIdFromClock,
    this._clock = currentEpochMs,
  });

  final PlaylistLibraryPort _playlists;
  final PlaylistIdFactory _newId;
  final EpochMsClock _clock;

  List<PlaylistSummary> _summaries = const [];
  PlaylistSummary? _opened;
  List<MediaItem> _openedTracks = const [];
  String? _errorMessage;
  bool _isAddingTracks = false;

  List<PlaylistSummary> get summaries => _summaries;
  PlaylistSummary? get opened => _opened;
  List<MediaItem> get openedTracks => _openedTracks;
  String? get errorMessage => _errorMessage;
  bool get isAddingTracks => _isAddingTracks;

  Future<void> load() => _run(_reloadSummaries);

  Future<void> create(String name) => _run(() async {
    await _playlists.createPlaylist(_newId(), name, _clock());
    await _reloadSummaries();
  });

  Future<void> delete(PlaylistSummary playlist) => _run(() async {
    await _playlists.deletePlaylist(playlist.id);
    if (_opened?.id == playlist.id) _closeOpened();
    await _reloadSummaries();
  });

  Future<void> open(PlaylistSummary playlist) => _run(() async {
    _openedTracks = await _playlists.listPlaylistTracks(playlist.id);
    _opened = playlist;
  });

  Future<void> addTracks(String playlistId, List<String> mediaIds) async {
    _isAddingTracks = true;
    notifyListeners();
    await _run(() async {
      try {
        await _playlists.addTracksToPlaylist(playlistId, mediaIds);
        await _reloadOpenedTracks(playlistId);
        await _reloadSummaries();
      } finally {
        _isAddingTracks = false;
      }
    });
  }

  Future<void> removeTrack(MediaItem item) => _run(() async {
    final current = _opened;
    if (current == null) return;
    await _playlists.removeTrackFromPlaylist(current.id, item.id);
    await _reloadOpenedTracks(current.id);
    await _reloadSummaries();
  });

  /// Relê os resumos (as capas vêm das faixas) e a playlist aberta.
  Future<void> reload() => _run(() async {
    if (_opened case final current?) await _reloadOpenedTracks(current.id);
    await _reloadSummaries();
  });

  void close() {
    _closeOpened();
    notifyListeners();
  }

  void _closeOpened() {
    _opened = null;
    _openedTracks = const [];
  }

  // A playlist aberta pode ter mudado durante a leitura.
  Future<void> _reloadOpenedTracks(String playlistId) async {
    final tracks = await _playlists.listPlaylistTracks(playlistId);
    if (_opened?.id == playlistId) _openedTracks = tracks;
  }

  Future<void> _reloadSummaries() async {
    _summaries = await _playlists.listPlaylists();
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
      _errorMessage = null;
    } on ArgyError catch (error) {
      _errorMessage = error.message;
    }
    notifyListeners();
  }
}
