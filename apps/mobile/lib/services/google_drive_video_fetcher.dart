import 'dart:async';
import 'dart:convert';

import '../domain/argy_error.dart';
import '../domain/downloads/google_drive_confirmation_form.dart';
import '../domain/downloads/google_drive_response_rules.dart';
import '../domain/downloads/http_content_range.dart';
import '../domain/downloads/video_container_signature.dart';
import 'download_cancel_token.dart';
import 'download_workspace_port.dart';
import 'drive_body_streams.dart';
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

  /// Depois de um vídeo já aceito, uma recusa é passageira (cota, erro do
  /// servidor) e não pode virar "não é um vídeo".
  Future<GoogleDriveFetchOutcome> _attempt(
    DriveHttpPort http,
    Uri downloadUrl,
    GoogleDriveTransfer transfer,
  ) async {
    final outcome = await _requestVideo(http, downloadUrl, transfer);
    if (outcome case GoogleDriveRejectedNonVideo(
      :final reason,
    ) when transfer.hasAcceptedVideo) {
      throw ArgyNetworkError(reason);
    }
    return outcome;
  }

  Future<GoogleDriveFetchOutcome> _requestVideo(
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
        return const GoogleDriveRejectedNonVideo(driveLoginRequiredReason);
      }
      response = await http.get(confirmUrl, rangeStart: offset);
      confirmed = true;
    }
    // Um 200 depois de pedir um trecho é o arquivo inteiro: regrava do zero.
    if (offset > 0 && response.statusCode != 200) {
      return _appendTail(response, transfer, offset);
    }
    return _validateAndStore(response, transfer, confirmedVirusScan: confirmed);
  }

  Future<GoogleDriveFetchOutcome> _appendTail(
    DriveHttpResponse response,
    GoogleDriveTransfer transfer,
    int offset,
  ) async {
    final range = parseTailContentRange(response.contentRange);
    final total = transfer.totalBytes;
    if (response.statusCode != 206 ||
        range == null ||
        range.start != offset ||
        (total != null && range.total != total)) {
      return _refuseTail(response, transfer);
    }
    transfer.totalBytes = range.total;
    await _workspace.writeVideoStream(
      transfer.tempPath,
      trackDriveProgress(_watched(response.body), transfer, offset),
      append: true,
    );
    return _completed(transfer);
  }

  Future<Never> _refuseTail(
    DriveHttpResponse response,
    GoogleDriveTransfer transfer,
  ) async {
    await response.body.listen(null).cancel();
    // 206 incompatível ou 416: o parcial não serve mais.
    if (response.statusCode == 206 || response.statusCode == 416) {
      transfer.hasPartialVideo = false;
    }
    throw ArgyNetworkError(
      'O Google Drive não retomou o download (HTTP ${response.statusCode}).',
    );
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
      final head = await _readHead(iterator);
      if (head.isEmpty) {
        return const GoogleDriveRejectedNonVideo(driveEmptyFileReason);
      }
      if (!isDriveVideoResponse(response.contentType, head)) {
        return GoogleDriveRejectedNonVideo(
          driveNotVideoReason(response.contentType),
        );
      }
      _acceptVideo(transfer, response, confirmedVirusScan);
      final chunks = replayHeadThenRest(head, () => _remaining(iterator));
      await _workspace.writeVideoStream(
        transfer.tempPath,
        trackDriveProgress(chunks, transfer, 0),
      );
      // Sem `await`, o erro surgiria durante o `finally`, sem ninguém ouvindo.
      return await _completed(transfer);
    } finally {
      await iterator.cancel();
    }
  }

  Future<List<int>> _readHead(StreamIterator<List<int>> iterator) async {
    final head = <int>[];
    while (head.length < videoSignatureProbeBytes &&
        await iterator.moveNext()) {
      head.addAll(iterator.current);
    }
    return head;
  }

  Stream<List<int>> _remaining(StreamIterator<List<int>> iterator) async* {
    while (await iterator.moveNext()) {
      yield iterator.current;
    }
  }

  void _acceptVideo(
    GoogleDriveTransfer transfer,
    DriveHttpResponse response,
    bool confirmedVirusScan,
  ) {
    transfer
      ..hasAcceptedVideo = true
      ..hasPartialVideo = true
      ..totalBytes = response.contentLength
      ..fileName = fileNameFromContentDisposition(response.contentDisposition)
      ..confirmedVirusScan = confirmedVirusScan;
  }

  Future<GoogleDriveVideoDownloaded> _completed(
    GoogleDriveTransfer transfer,
  ) async {
    final written = await _partialBytes(transfer);
    final total = transfer.totalBytes;
    if (total != null && written != total) {
      // Bytes a mais significam um trecho errado: continuar não conserta.
      if (written > total) transfer.hasPartialVideo = false;
      throw ArgyNetworkError(
        'O download não tem o tamanho esperado ($written de $total bytes).',
      );
    }
    return GoogleDriveVideoDownloaded(
      bytesWritten: written,
      confirmedVirusScan: transfer.confirmedVirusScan,
      isSizeVerified: total != null,
      fileName: transfer.fileName,
    );
  }

  Stream<List<int>> _watched(Stream<List<int>> body) =>
      watchDriveBody(body, _stallLimit);

  bool _isHtml(DriveHttpResponse response) =>
      response.contentType.toLowerCase().startsWith('text/html');
}
