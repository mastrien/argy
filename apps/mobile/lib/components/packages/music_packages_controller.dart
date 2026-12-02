import 'package:flutter/foundation.dart';

import '../../domain/argy_error.dart';
import '../../domain/media/media_item.dart';
import '../../services/app_settings_port.dart';
import '../../services/download_cancel_token.dart';
import '../../services/media_library_port.dart';
import '../../services/music_package_exporter.dart';
import '../../services/music_package_importer.dart';
import '../../services/music_package_services.dart';
import '../shared/dispose_safe_notifier.dart';

enum PackagesOutcomeKind { success, warning, error }

final class PackagesOutcome {
  const PackagesOutcome(this.kind, this.title, [this.lines = const []]);

  final PackagesOutcomeKind kind;
  final String title;
  final List<String> lines;
}

class MusicPackagesController extends ChangeNotifier with DisposeSafeNotifier {
  MusicPackagesController({
    required this._packages,
    required this._library,
    required this._settings,
  });

  final MusicPackageServices _packages;
  final MediaLibraryPort _library;
  final AppSettingsPort _settings;

  DownloadCancelToken? _token;
  String? _pickedZipPath;
  String? _busyLabel;
  ({int done, int total})? _progress;
  PackagesOutcome? _outcome;

  bool get isBusy => _busyLabel != null;

  /// A leitura do pacote não tem como ser interrompida; só exportar e importar.
  bool get canCancel => isBusy && _token != null;
  String? get busyLabel => _busyLabel;
  ({int done, int total})? get progress => _progress;
  PackagesOutcome? get outcome => _outcome;

  void dismissOutcome() {
    _outcome = null;
    notifyListeners();
  }

  void cancel() => _token?.cancel();

  Future<void> exportTracks(List<String> ids) async {
    final token = _begin('Exportando pacote…');
    try {
      final items = await _chosenItems(ids);
      final directory = await _packagesDirectory();
      final result = await _packages.exporter.export(
        items,
        directory: directory,
        cancelToken: token,
        onProgress: _report,
      );
      _finish(_exportOutcome(result));
    } on DownloadCancelled {
      _finish(
        const PackagesOutcome(
          PackagesOutcomeKind.warning,
          'Exportação cancelada',
        ),
      );
    } on ArgyError catch (error) {
      _finish(
        PackagesOutcome(
          PackagesOutcomeKind.error,
          'Não foi possível exportar',
          [error.message],
        ),
      );
    } on Object catch (error) {
      _finish(_unexpected('exportar', error));
    }
  }

  /// Escolhe e valida o `.zip`. Devolve `null` se o usuário desistiu ou se o
  /// arquivo não presta (o motivo fica em [outcome]).
  Future<PackagePreview?> openPackageForImport() async {
    _begin('Lendo pacote…', cancellable: false);
    try {
      final path = await _packages.picker.pickPackageZip();
      if (path == null) {
        _finish(null);
        return null;
      }
      _pickedZipPath = path;
      final preview = await _packages.importer.inspect(path);
      _busyLabel = null;
      notifyListeners();
      return preview;
    } on ArgyError catch (error) {
      await _forgetPickedZip();
      _finish(
        PackagesOutcome(
          PackagesOutcomeKind.error,
          'Não foi possível abrir o pacote',
          [error.message],
        ),
      );
      return null;
    } on Object catch (error) {
      await _forgetPickedZip();
      _finish(_unexpected('abrir o pacote', error));
      return null;
    }
  }

  /// O usuário voltou da seleção sem importar nada.
  Future<void> discardPreview(PackagePreview preview) async {
    await _closeQuietly(preview);
    await _forgetPickedZip();
    _finish(null);
  }

  Future<void> importTracks(PackagePreview preview, Set<String> ids) async {
    final token = _begin('Importando…');
    try {
      final result = await _packages.importer.import(
        preview,
        ids,
        cancelToken: token,
        onProgress: _report,
      );
      _finish(_importOutcome(result));
    } on ArgyError catch (error) {
      _finish(
        PackagesOutcome(
          PackagesOutcomeKind.error,
          'Não foi possível importar',
          [error.message],
        ),
      );
    } on Object catch (error) {
      _finish(_unexpected('importar', error));
    } finally {
      await _closeQuietly(preview);
      await _forgetPickedZip();
    }
  }

  PackagesOutcome _unexpected(String action, Object error) => PackagesOutcome(
    PackagesOutcomeKind.error,
    'Não foi possível $action',
    ['Falha inesperada: $error'],
  );

  DownloadCancelToken _begin(String label, {bool cancellable = true}) {
    final token = DownloadCancelToken();
    _token = cancellable ? token : null;
    _busyLabel = label;
    _progress = null;
    _outcome = null;
    notifyListeners();
    return token;
  }

  void _report(int done, int total) {
    _progress = (done: done, total: total);
    notifyListeners();
  }

  void _finish(PackagesOutcome? outcome) {
    _token = null;
    _busyLabel = null;
    _progress = null;
    _outcome = outcome;
    notifyListeners();
  }

  Future<List<MediaItem>> _chosenItems(List<String> ids) async {
    final all = await _library.listMediaItems(const MediaLibraryFilter());
    final byId = {for (final item in all) item.id: item};
    return [for (final id in ids) ?byId[id]];
  }

  Future<String> _packagesDirectory() async {
    final base = (await _settings.loadAppSettings()).outputDirectory;
    final trimmed = base.endsWith('/')
        ? base.substring(0, base.length - 1)
        : base;
    return '$trimmed/Pacotes';
  }

  Future<void> _closeQuietly(PackagePreview preview) async {
    try {
      await preview.close();
    } on Object {
      // Fechar é só liberar recursos; o resultado da operação já está decidido.
    }
  }

  Future<void> _forgetPickedZip() async {
    final path = _pickedZipPath;
    _pickedZipPath = null;
    if (path == null) return;
    try {
      await _packages.files.deleteIfExists(path);
    } on ArgyError {
      // A cópia fica no cache do sistema, que o Android limpa sozinho.
    }
  }

  PackagesOutcome _exportOutcome(PackageExportResult result) {
    final count = result.exportedCount;
    return PackagesOutcome(
      result.skipped.isEmpty
          ? PackagesOutcomeKind.success
          : PackagesOutcomeKind.warning,
      count == 1
          ? 'Pacote criado com 1 faixa'
          : 'Pacote criado com $count faixas',
      [
        result.path,
        for (final skipped in result.skipped)
          '"${skipped.title}" ficou de fora: ${skipped.reason}',
      ],
    );
  }

  PackagesOutcome _importOutcome(PackageImportResult result) {
    if (result.wasCancelled) {
      return const PackagesOutcome(
        PackagesOutcomeKind.warning,
        'Importação cancelada',
        ['Nada foi adicionado à biblioteca.'],
      );
    }
    final count = result.importedCount;
    final title = count == 1 ? '1 faixa importada' : '$count faixas importadas';
    final hasWarnings =
        result.failures.isNotEmpty || result.skippedDuplicates.isNotEmpty;
    return PackagesOutcome(
      hasWarnings ? PackagesOutcomeKind.warning : PackagesOutcomeKind.success,
      title,
      [
        for (final duplicate in result.skippedDuplicates)
          '"${duplicate.title}" ignorada: áudio duplicado de '
              '"${duplicate.existingTitle}".',
        for (final failure in result.failures)
          '"${failure.title}" não foi importada: ${failure.reason}',
      ],
    );
  }
}
