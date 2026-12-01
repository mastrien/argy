import 'dart:async';
import 'dart:convert';

import '../domain/argy_error.dart';
import '../domain/downloads/google_drive_confirmation_form.dart';
import '../domain/downloads/google_drive_response_rules.dart';
import '../domain/downloads/http_content_range.dart';
import '../domain/downloads/video_container_signature.dart';
import 'download_cancel_token.dart';
import 'download_workspace_port.dart';
import 'drive_http_port.dart';
import 'google_drive_fetch_outcome.dart';
import 'google_drive_transfer.dart';
import 'interrupted_download_retry.dart';
import 'media_tools_port.dart';

/// Sem bytes novos por este tempo, a conexão é tratada como perdida.
const Duration driveStallLimit = Duration(seconds: 60);

typedef DriveHttpPortFactory = DriveHttpPort Function();

class GoogleDriveVideoFetcher {
  const GoogleDriveVideoFetcher(
    this._newHttp,
    this._workspace, {
    this._wait = Future<void>.delayed,
    this._stallLimit = driveStallLimit,
  });

  // Um cliente por busca: o cookie jar não pode vazar entre downloads.
  final DriveHttpPortFactory _newHttp;
  final DownloadWorkspacePort _workspace;
  final RetryWait _wait;
  final Duration _stallLimit;

  /// Valida antes de gravar: se a resposta não for vídeo, nada vai ao disco.
  /// Quedas de rede são retomadas de onde pararam, se o Drive permitir.
  ///
  /// Cancelar interrompe o stream no próximo chunk (lança `DownloadCancelled`)
  /// e fecha o cliente, o que também aborta um stream parado. `onProgress`
  /// recebe 0-100 quando o servidor informa o tamanho.
  Future<GoogleDriveFetchOutcome> fetch(
    Uri downloadUrl,
    String tempPath, {
    required DownloadCancelToken cancelToken,
    required ProgressCallback onProgress,
    Future<void> Function(int nextAttempt, int bytes)? onRetry,
  }) async {
    final http = _newHttp();
    // Um stream parado nunca entrega o próximo chunk: fechar o cliente o aborta.
    final stopListening = cancelToken.onCancel(() => unawaited(http.close()));
    final transfer = GoogleDriveTransfer(tempPath, cancelToken, onProgress);
    try {
      return await retryInterruptedDownload(
        attempt: () => _attempt(http, downloadUrl, transfer),
        bytesOnDisk: () => _partialBytes(transfer),
        onRetry: onRetry ?? (_, _) async {},
        cancelToken: cancelToken,
        wait: _wait,
      );
    } finally {
      stopListening();
      await http.close();
    }
  }

  Future<int> _partialBytes(GoogleDriveTransfer transfer) async =>
      transfer.hasPartialVideo
      ? await _workspace.fileSizeBytes(transfer.tempPath) ?? 0
      : 0;

  Future<GoogleDriveFetchOutcome> _attempt(
    DriveHttpPort http,
    Uri downloadUrl,
    GoogleDriveTransfer transfer,
  ) async {
    final offset = await _partialBytes(transfer);
    var response = await http.get(downloadUrl, rangeStart: offset);
    var confirmed = false;
    if (response.isSuccess && _isHtml(response)) {
      final html = await utf8.decodeStream(_watched(response.body));
      final confirmUrl = extractGoogleDriveConfirmationUrl(html, downloadUrl);
      if (confirmUrl == null) {
        return _reject(offset, driveLoginRequiredReason);
      }
      response = await http.get(confirmUrl, rangeStart: offset);
      confirmed = true;
    }
    if (offset > 0) return _resume(response, transfer, offset, confirmed);
    return _validateAndStore(response, transfer, confirmedVirusScan: confirmed);
  }

  /// Depois de um vídeo já aceito, uma recusa é passageira (cota, erro do
  /// servidor) e não pode virar "não é um vídeo".
  GoogleDriveRejectedNonVideo _reject(int offset, String reason) {
    if (offset > 0) throw ArgyNetworkError(reason);
    return GoogleDriveRejectedNonVideo(reason);
  }

  Future<GoogleDriveFetchOutcome> _resume(
    DriveHttpResponse response,
    GoogleDriveTransfer transfer,
    int offset,
    bool confirmed,
  ) async {
    // O servidor ignorou o Range e mandou o arquivo inteiro: regrava do zero.
    if (response.statusCode == 200) {
      final outcome = await _validateAndStore(
        response,
        transfer,
        confirmedVirusScan: confirmed,
      );
      if (outcome case GoogleDriveRejectedNonVideo(:final reason)) {
        throw ArgyNetworkError(reason);
      }
      return outcome;
    }
    final range = parseTailContentRange(response.contentRange);
    final total = transfer.totalBytes;
    if (response.statusCode != 206 ||
        range == null ||
        range.start != offset ||
        (total != null && range.total != total)) {
      await response.body.listen(null).cancel();
      // 206 incompatível ou 416: o parcial não serve mais.
      if (response.statusCode == 206 || response.statusCode == 416) {
        transfer.hasPartialVideo = false;
      }
      throw ArgyNetworkError(
        'O Google Drive não retomou o download (HTTP ${response.statusCode}).',
      );
    }
    transfer.totalBytes = range.total;
    await _workspace.writeVideoStream(
      transfer.tempPath,
      _tracked(_watched(response.body), transfer, offset),
      append: true,
    );
    return _completed(transfer);
  }

  Future<GoogleDriveFetchOutcome> _validateAndStore(
    DriveHttpResponse response,
    GoogleDriveTransfer transfer, {
    required bool confirmedVirusScan,
  }) async {
    if (!response.isSuccess) {
      await _watched(response.body).drain<void>();
      return GoogleDriveRejectedNonVideo(
        driveInaccessibleReason(response.statusCode),
      );
    }
    final iterator = StreamIterator<List<int>>(_watched(response.body));
    try {
      final head = <int>[];
      while (head.length < videoSignatureProbeBytes &&
          await iterator.moveNext()) {
        head.addAll(iterator.current);
      }
      if (head.isEmpty) {
        return const GoogleDriveRejectedNonVideo(driveEmptyFileReason);
      }
      if (!isDriveVideoResponse(response.contentType, head)) {
        return GoogleDriveRejectedNonVideo(
          driveNotVideoReason(response.contentType),
        );
      }
      transfer
        ..hasPartialVideo = true
        ..totalBytes = response.contentLength
        ..fileName = fileNameFromContentDisposition(response.contentDisposition)
        ..confirmedVirusScan = confirmedVirusScan;
      await _workspace.writeVideoStream(
        transfer.tempPath,
        _tracked(_headThenRest(head, iterator), transfer, 0),
      );
      // Sem `await`, o erro surgiria durante o `finally`, sem ninguém ouvindo.
      return await _completed(transfer);
    } finally {
      await iterator.cancel();
    }
  }

  Future<GoogleDriveVideoDownloaded> _completed(
    GoogleDriveTransfer transfer,
  ) async {
    final written = await _partialBytes(transfer);
    final total = transfer.totalBytes;
    if (total != null && written < total) {
      throw ArgyNetworkError(
        'A conexão encerrou antes do fim ($written de $total bytes).',
      );
    }
    return GoogleDriveVideoDownloaded(
      bytesWritten: written,
      confirmedVirusScan: transfer.confirmedVirusScan,
      isSizeVerified: total != null,
      fileName: transfer.fileName,
    );
  }

  Stream<List<int>> _watched(Stream<List<int>> body) => body
      .timeout(_stallLimit)
      .handleError(
        (Object error) =>
            throw ArgyNetworkError('Conexão com o Drive interrompida: $error'),
        test: (error) => error is! ArgyError,
      );

  Stream<List<int>> _headThenRest(
    List<int> head,
    StreamIterator<List<int>> rest,
  ) async* {
    yield head;
    while (await rest.moveNext()) {
      yield rest.current;
    }
  }

  Stream<List<int>> _tracked(
    Stream<List<int>> chunks,
    GoogleDriveTransfer transfer,
    int alreadyReceived,
  ) {
    var received = alreadyReceived;
    return chunks.map((chunk) {
      if (transfer.cancelToken.isCancelled) {
        throw DownloadCancelled(transfer.cancelToken.reason);
      }
      received += chunk.length;
      final total = transfer.totalBytes;
      if (total != null && total > 0) {
        transfer.onProgress(received * 100 ~/ total);
      }
      return chunk;
    });
  }

  bool _isHtml(DriveHttpResponse response) =>
      response.contentType.toLowerCase().startsWith('text/html');
}
