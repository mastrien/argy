import 'package:flutter/foundation.dart';

import '../../domain/argy_error.dart';
import '../../domain/media/media_category.dart';
import '../../domain/media/media_item.dart';
import '../../domain/media/media_track_filter.dart';
import '../../services/media_library_port.dart';
import '../shared/dispose_safe_notifier.dart';

class PlaylistTrackPickerController extends ChangeNotifier
    with DisposeSafeNotifier {
  PlaylistTrackPickerController({
    required this._library,
    required this._idsInPlaylist,
    this._onlyWithAudio = false,
  });

  final MediaLibraryPort _library;
  final Set<String> _idsInPlaylist;
  final bool _onlyWithAudio;

  // A ordem de inserção é a ordem em que as faixas entram na playlist.
  final Set<String> _selectedIds = <String>{};
  List<MediaItem> _tracks = const [];
  String _query = '';
  MediaCategory? _category;
  bool _isLoading = true;
  String? _errorMessage;

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  bool get hasNoTracks => _tracks.isEmpty;
  MediaCategory? get category => _category;
  List<String> get selectedIds => List.unmodifiable(_selectedIds);
  List<MediaItem> get visibleTracks =>
      filterMediaTracks(_tracks, query: _query, category: _category);

  bool isInPlaylist(MediaItem item) => _idsInPlaylist.contains(item.id);
  bool isSelected(MediaItem item) => _selectedIds.contains(item.id);

  List<String> get _visiblePickableIds => [
    for (final item in visibleTracks)
      if (!isInPlaylist(item)) item.id,
  ];

  bool get canToggleVisible => _visiblePickableIds.isNotEmpty;

  bool get areAllVisibleSelected =>
      canToggleVisible && _visiblePickableIds.every(_selectedIds.contains);

  Future<void> load() async {
    try {
      final all = await _library.listMediaItems(const MediaLibraryFilter());
      _tracks = [
        for (final track in all)
          if (!_onlyWithAudio || track.hasLocalAudio) track,
      ];
      _errorMessage = null;
    } on ArgyError catch (error) {
      _errorMessage = error.message;
    }
    _isLoading = false;
    notifyListeners();
  }

  void search(String query) {
    _query = query;
    notifyListeners();
  }

  void filterByCategory(MediaCategory? category) {
    _category = category;
    notifyListeners();
  }

  void toggle(MediaItem item) {
    if (isInPlaylist(item)) return;
    if (!_selectedIds.remove(item.id)) _selectedIds.add(item.id);
    notifyListeners();
  }

  /// Só mexe no que a busca e o filtro mostram; o resto da seleção fica.
  void toggleAllVisible() {
    if (areAllVisibleSelected) {
      _selectedIds.removeAll(_visiblePickableIds);
    } else {
      _selectedIds.addAll(_visiblePickableIds);
    }
    notifyListeners();
  }
}
