import 'package:flutter/foundation.dart';

import '../../domain/argy_error.dart';
import '../../domain/media/media_category.dart';
import '../../domain/media/media_item.dart';
import '../../domain/media/media_metadata_edit.dart';
import '../../domain/media/playlist_summary.dart';
import '../../services/media_library_port.dart';
import '../../services/media_metadata_editor.dart';
import '../../services/playlist_library_port.dart';
import '../shared/dispose_safe_notifier.dart';

class MediaLibraryController extends ChangeNotifier with DisposeSafeNotifier {
  MediaLibraryController({
    required this.category,
    required this._library,
    required this._playlists,
    required this._editor,
  });

  final MediaCategory category;
  final MediaLibraryPort _library;
  final PlaylistLibraryPort _playlists;
  final MediaMetadataEditor _editor;

  List<MediaItem> _items = const [];
  String _searchQuery = '';
  bool _isLoading = false;
  String? _errorMessage;

  List<MediaItem> get items => _items;
  String get searchQuery => _searchQuery;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  Future<void> load() => _run(() async {
    _items = await _library.listMediaItems(
      MediaLibraryFilter(category: category, searchQuery: _searchQuery),
    );
  });

  Future<void> search(String query) {
    _searchQuery = query;
    return load();
  }

  Future<void> reclassify(MediaItem item, MediaCategory target) =>
      _run(() async {
        await _library.updateMediaCategory(item.id, target);
        await _reloadItems();
      });

  /// A falha é lançada para o diálogo de edição mostrar.
  Future<MediaItem> editMetadata(MediaItem item, MediaMetadataEdit edit) async {
    final updated = await _editor.apply(item, edit);
    await load();
    return updated;
  }

  Future<void> delete(MediaItem item) => _run(() async {
    await _library.deleteMediaItem(item.id);
    await _reloadItems();
  });

  Future<void> addToPlaylist(MediaItem item, String playlistId) =>
      _run(() => _playlists.addTrackToPlaylist(playlistId, item.id));

  Future<List<PlaylistSummary>> listPlaylists() => _playlists.listPlaylists();

  Future<void> _reloadItems() async {
    _items = await _library.listMediaItems(
      MediaLibraryFilter(category: category, searchQuery: _searchQuery),
    );
  }

  Future<void> _run(Future<void> Function() action) async {
    _isLoading = true;
    notifyListeners();
    try {
      await action();
      _errorMessage = null;
    } on ArgyError catch (error) {
      _errorMessage = error.message;
    }
    _isLoading = false;
    notifyListeners();
  }
}
