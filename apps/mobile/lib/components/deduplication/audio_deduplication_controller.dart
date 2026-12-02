import 'package:flutter/foundation.dart';

import '../../domain/argy_error.dart';
import '../../domain/media/audio_duplicate_group.dart';
import '../../domain/package/package_size_label.dart';
import '../../services/audio_deduplication_service.dart';
import '../../services/download_cancel_token.dart';
import '../shared/dispose_safe_notifier.dart';

enum DeduplicationOutcomeKind { success, warning, error }

final class DeduplicationOutcome {
  const DeduplicationOutcome(this.kind, this.title, [this.lines = const []]);

  final DeduplicationOutcomeKind kind;
  final String title;
  final List<String> lines;
}

class AudioDeduplicationController extends ChangeNotifier
    with DisposeSafeNotifier {
  AudioDeduplicationController(this._service);

  final AudioDeduplicationService _service;

  DownloadCancelToken? _token;
  String? _busyLabel;
  ({int done, int total})? _progress;
  AudioDeduplicationScanResult? _scanResult;
  final Map<String, String> _keptIdByHash = {};
  DeduplicationOutcome? _outcome;

  bool get isBusy => _busyLabel != null;
  String? get busyLabel => _busyLabel;
  ({int done, int total})? get progress => _progress;
  AudioDeduplicationScanResult? get scanResult => _scanResult;
  DeduplicationOutcome? get outcome => _outcome;

  String selectedKeptIdFor(AudioDuplicateGroup group) =>
      _keptIdByHash[group.audioHash] ?? group.kept.id;

  void selectKept(String audioHash, String mediaId) {
    _keptIdByHash[audioHash] = mediaId;
    notifyListeners();
  }

  void dismissOutcome() {
    _outcome = null;
    notifyListeners();
  }

  void cancel() => _token?.cancel();

  Future<void> startScan() async {
    final token = _begin('Analisando áudios da biblioteca…');
    try {
      final result = await _service.scan(
        cancelToken: token,
        onProgress: _report,
      );
      _scanResult = result;
      _keptIdByHash
        ..clear()
        ..addEntries([
          for (final group in result.groups)
            MapEntry(group.audioHash, group.kept.id),
        ]);
      _finish(_scanOutcome(result));
    } on DownloadCancelled {
      _finish(
        const DeduplicationOutcome(
          DeduplicationOutcomeKind.warning,
          'Verificação cancelada',
        ),
      );
    } on ArgyError catch (error) {
      _finish(
        DeduplicationOutcome(
          DeduplicationOutcomeKind.error,
          'Não foi possível verificar duplicatas',
          [error.message],
        ),
      );
    } on Object catch (error) {
      _finish(
        DeduplicationOutcome(
          DeduplicationOutcomeKind.error,
          'Não foi possível verificar duplicatas',
          ['Falha inesperada: $error'],
        ),
      );
    }
  }

  Future<void> removeSelectedDuplicates() async {
    final current = _scanResult;
    if (current == null || current.groups.isEmpty) return;
    final token = _begin('Removendo duplicatas…');
    try {
      final cleanup = await _service.removeDuplicates(
        current.groups,
        keptIdByHash: Map.unmodifiable(_keptIdByHash),
        cancelToken: token,
        onProgress: _report,
      );
      _scanResult = null;
      _keptIdByHash.clear();
      _finish(_cleanupOutcome(cleanup));
    } on DownloadCancelled {
      _finish(
        const DeduplicationOutcome(
          DeduplicationOutcomeKind.warning,
          'Remoção cancelada',
        ),
      );
    } on ArgyError catch (error) {
      _finish(
        DeduplicationOutcome(
          DeduplicationOutcomeKind.error,
          'Não foi possível remover duplicatas',
          [error.message],
        ),
      );
    } on Object catch (error) {
      _finish(
        DeduplicationOutcome(
          DeduplicationOutcomeKind.error,
          'Não foi possível remover duplicatas',
          ['Falha inesperada: $error'],
        ),
      );
    }
  }

  DownloadCancelToken _begin(String label) {
    final token = DownloadCancelToken();
    _token = token;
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

  void _finish(DeduplicationOutcome outcome) {
    _token = null;
    _busyLabel = null;
    _progress = null;
    _outcome = outcome;
    notifyListeners();
  }

  DeduplicationOutcome _scanOutcome(AudioDeduplicationScanResult result) {
    final lines = <String>[];
    if (result.hashedNewCount > 0) {
      lines.add(
        '${result.hashedNewCount} faixas antigas tiveram o hash indexado.',
      );
    }
    if (result.unreadableCount > 0) {
      lines.add(
        '${result.unreadableCount} faixas não puderam ser lidas no disco.',
      );
    }
    if (result.groups.isEmpty) {
      return DeduplicationOutcome(
        result.unreadableCount > 0
            ? DeduplicationOutcomeKind.warning
            : DeduplicationOutcomeKind.success,
        'Nenhuma duplicata encontrada (${result.totalItems} faixas verificadas)',
        lines,
      );
    }
    final duplicates = result.duplicateItemCount;
    final space = formatPackageSizeLabel(result.totalReclaimableBytes);
    lines.insert(
      0,
      '$duplicates cópias extras podem ser removidas (~$space liberados).',
    );
    return DeduplicationOutcome(
      DeduplicationOutcomeKind.warning,
      result.groups.length == 1
          ? '1 grupo de áudios duplicados'
          : '${result.groups.length} grupos de áudios duplicados',
      lines,
    );
  }

  DeduplicationOutcome _cleanupOutcome(AudioDeduplicationCleanupResult result) {
    final space = formatPackageSizeLabel(result.freedBytes);
    final count = result.removedCount;
    final title = count == 1
        ? '1 cópia duplicada removida ($space)'
        : '$count cópias duplicadas removidas ($space)';
    return DeduplicationOutcome(
      result.failedTitles.isEmpty
          ? DeduplicationOutcomeKind.success
          : DeduplicationOutcomeKind.warning,
      title,
      [
        for (final failed in result.failedTitles)
          'Não foi possível remover "$failed".',
      ],
    );
  }
}
