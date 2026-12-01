import 'package:flutter/foundation.dart';

import '../../services/music_package_importer.dart';

class PackageImportSelectionController extends ChangeNotifier {
  /// O que já está na biblioteca começa desmarcado: importar de novo
  /// duplicaria a faixa, mas a decisão continua do usuário.
  PackageImportSelectionController(this.tracks)
    : _selectedIds = {
        for (final entry in tracks)
          if (!entry.alreadyInLibrary) entry.track.id,
      };

  final List<PackageTrackPreview> tracks;
  final Set<String> _selectedIds;

  Set<String> get selectedIds => Set.unmodifiable(_selectedIds);
  int get selectedCount => _selectedIds.length;
  bool get areAllSelected => _selectedIds.length == tracks.length;
  int get alreadyInLibraryCount =>
      tracks.where((entry) => entry.alreadyInLibrary).length;

  int get selectedBytes => tracks
      .where((entry) => _selectedIds.contains(entry.track.id))
      .fold(0, (sum, entry) => sum + entry.audioBytes);

  bool isSelected(PackageTrackPreview entry) =>
      _selectedIds.contains(entry.track.id);

  void toggle(PackageTrackPreview entry) {
    if (!_selectedIds.remove(entry.track.id)) _selectedIds.add(entry.track.id);
    notifyListeners();
  }

  void toggleAll() {
    if (areAllSelected) {
      _selectedIds.clear();
    } else {
      _selectedIds.addAll(tracks.map((entry) => entry.track.id));
    }
    notifyListeners();
  }
}
