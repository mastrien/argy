import 'dart:async';
import 'dart:developer';

import '../domain/argy_error.dart';
import '../domain/downloads/yt_dlp_checksums.dart';
import 'download_cancel_token.dart';
import 'yt_dlp_update_ports.dart';

const Duration ytDlpCheckInterval = Duration(hours: 24);
const Duration ytDlpRetryAfterFailure = Duration(minutes: 15);
const Duration ytDlpMaxUpdateWait = Duration(seconds: 45);

/// Mantém o yt-dlp atualizado sem trocar o arquivo de um processo em execução.
///
/// Baixar e conferir só escrevem num arquivo à parte, então uma execução pode
/// desistir de esperar a qualquer momento. A troca acontece apenas sem nenhum
/// yt-dlp rodando, e nenhuma execução começa enquanto ela dura.
class YtDlpUpdateCoordinator implements YtDlpRunGuard {
  YtDlpUpdateCoordinator({
    required this._source,
    required this._installation,
    this._clock = DateTime.now,
    this._maxWait = ytDlpMaxUpdateWait,
  });

  final YtDlpReleaseSource _source;
  final YtDlpInstallation _installation;
  final DateTime Function() _clock;
  final Duration _maxWait;

  Future<void>? _preparation;
  DateTime? _preparationStartedAt;
  DateTime? _lastFailureAt;
  String? _verifiedUpdatePath;
  Future<void>? _swap;
  int _activeRuns = 0;

  @override
  Future<T> run<T>(
    Future<T> Function() execution, {
    DownloadCancelToken? cancelToken,
  }) async {
    await _waitForPreparation(cancelToken);
    await _enter();
    try {
      return await execution();
    } finally {
      _activeRuns--;
    }
  }

  // Entre o fim do laço e o incremento não há `await`: uma troca não começa
  // com esta execução já liberada.
  Future<void> _enter() async {
    while (true) {
      final swap = _swap;
      if (swap != null) {
        await swap;
        continue;
      }
      if (_activeRuns > 0 || _verifiedUpdatePath == null) break;
      _swap = _applyVerifiedUpdate(_verifiedUpdatePath!);
    }
    _activeRuns++;
  }

  // O prazo conta do início da preparação: uma que travou não atrasa as
  // execuções seguintes.
  Future<void> _waitForPreparation(DownloadCancelToken? cancelToken) async {
    if (_preparation == null) {
      _preparationStartedAt = _clock();
      _preparation = _prepare().whenComplete(() => _preparation = null);
    }
    final preparation = _preparation;
    final remaining = _maxWait - _clock().difference(_preparationStartedAt!);
    if (preparation == null || remaining <= Duration.zero) return;
    final released = Completer<void>();
    void release() {
      if (!released.isCompleted) released.complete();
    }

    final timer = Timer(remaining, release);
    final stopListening = cancelToken?.onCancel(release);
    unawaited(preparation.whenComplete(release));
    await released.future;
    timer.cancel();
    stopListening?.call();
  }

  // Nunca lança: sem atualização, o yt-dlp instalado continua valendo.
  Future<void> _prepare() async {
    try {
      if (_verifiedUpdatePath != null || !await _isCheckDue()) return;
      await _downloadIfOutdated();
    } on Object catch (error) {
      _lastFailureAt = _clock();
      log('Atualização do yt-dlp falhou: $error', name: 'argy.ytdlp');
    }
  }

  Future<bool> _isCheckDue() async {
    final failedAt = _lastFailureAt;
    if (failedAt != null &&
        _clock().difference(failedAt) < ytDlpRetryAfterFailure) {
      return false;
    }
    final checkedAt = await _installation.loadLastCheck();
    if (checkedAt == null) return true;
    final age = _clock().difference(checkedAt);
    // Relógio atrasado depois da checagem não pode adiar para sempre.
    return age.isNegative || age >= ytDlpCheckInterval;
  }

  Future<void> _downloadIfOutdated() async {
    final expected = findSha256Checksum(await _source.fetchLatestChecksums());
    if (expected == null) {
      throw const ArgyUpdateError('A release não publica o SHA-256 do yt-dlp.');
    }
    final installedPath = await _installation.binaryPath();
    if (await _installation.sha256Of(installedPath) == expected) {
      return _installation.saveLastCheck(_clock());
    }
    final stagedPath = '$installedPath.update';
    try {
      await _source.downloadLatestBinary(stagedPath);
      if (await _installation.sha256Of(stagedPath) != expected) {
        throw const ArgyUpdateError('SHA-256 do yt-dlp baixado não confere.');
      }
    } on Object {
      await _installation.discard(stagedPath);
      rethrow;
    }
    _verifiedUpdatePath = stagedPath;
  }

  Future<void> _applyVerifiedUpdate(String stagedPath) async {
    try {
      // `Future.sync` adia até uma exceção síncrona: o `finally` só pode rodar
      // depois de `_swap` estar atribuído, senão `_enter` gira para sempre.
      await Future.sync(() => _installation.replaceBinary(stagedPath));
      await _installation.saveLastCheck(_clock());
    } on Object catch (error) {
      _lastFailureAt = _clock();
      log('Troca do yt-dlp falhou: $error', name: 'argy.ytdlp');
    } finally {
      _verifiedUpdatePath = null;
      _swap = null;
    }
  }
}
