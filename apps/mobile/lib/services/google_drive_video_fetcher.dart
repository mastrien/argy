import 'dart:async';
import 'dart:convert';

import '../domain/downloads/google_drive_confirmation_form.dart';
import '../domain/downloads/video_container_signature.dart';
import 'download_cancel_token.dart';
import 'download_workspace_port.dart';
import 'drive_http_port.dart';
import 'media_tools_port.dart';

sealed class GoogleDriveFetchOutcome {
  const GoogleDriveFetchOutcome();
}

final class GoogleDriveVideoDownloaded extends GoogleDriveFetchOutcome {
  const GoogleDriveVideoDownloaded({
    required this.bytesWritten,
    required this.confirmedVirusScan,
    this.fileName,
  });

  final int bytesWritten;
  final bool confirmedVirusScan;
  final String? fileName;
}

final class GoogleDriveRejectedNonVideo extends GoogleDriveFetchOutcome {
  const GoogleDriveRejectedNonVideo(this.reason);

  final String reason;
}

typedef DriveHttpPortFactory = DriveHttpPort Function();

class GoogleDriveVideoFetcher {
  const GoogleDriveVideoFetcher(this._newHttp, this._workspace);

  // Um cliente por busca: o cookie jar não pode vazar entre downloads.
  final DriveHttpPortFactory _newHttp;
  final DownloadWorkspacePort _workspace;

  /// Valida antes de gravar: se a resposta não for vídeo, nada vai ao disco.
  ///
  /// Cancelar interrompe o stream no próximo chunk (lança `DownloadCancelled`)
  /// e fecha o cliente, o que também aborta um stream parado. `onProgress`
  /// recebe 0-100 quando o servidor informa o tamanho.
  Future<GoogleDriveFetchOutcome> fetch(
    Uri downloadUrl,
    String tempPath, {
    required DownloadCancelToken cancelToken,
    required ProgressCallback onProgress,
  }) async {
    final http = _newHttp();
    // Um stream parado nunca entrega o próximo chunk: fechar o cliente o aborta.
    final stopListening = cancelToken.onCancel(() => unawaited(http.close()));
    try {
      return await _fetchWith(
        http,
        downloadUrl,
        tempPath,
        cancelToken,
        onProgress,
      );
    } finally {
      stopListening();
      await http.close();
    }
  }

  Future<GoogleDriveFetchOutcome> _fetchWith(
    DriveHttpPort http,
    Uri downloadUrl,
    String tempPath,
    DownloadCancelToken cancelToken,
    ProgressCallback onProgress,
  ) async {
    final transfer = _Transfer(tempPath, cancelToken, onProgress);
    final first = await http.get(downloadUrl);
    if (!first.isSuccess) return _discardAndReject(first);
    if (!first.contentType.toLowerCase().startsWith('text/html')) {
      return _validateAndStore(first, transfer, confirmedVirusScan: false);
    }
    final html = await utf8.decodeStream(first.body);
    final confirmUrl = extractGoogleDriveConfirmationUrl(html, downloadUrl);
    if (confirmUrl == null) {
      return const GoogleDriveRejectedNonVideo(
        'O link do Google Drive exige login ou não aponta para um vídeo público.',
      );
    }
    final confirmed = await http.get(confirmUrl);
    return _validateAndStore(confirmed, transfer, confirmedVirusScan: true);
  }

  Future<GoogleDriveFetchOutcome> _discardAndReject(
    DriveHttpResponse response,
  ) async {
    await response.body.drain<void>();
    return _inaccessible(response.statusCode);
  }

  Future<GoogleDriveFetchOutcome> _validateAndStore(
    DriveHttpResponse response,
    _Transfer transfer, {
    required bool confirmedVirusScan,
  }) async {
    if (!response.isSuccess) return _discardAndReject(response);
    final iterator = StreamIterator<List<int>>(response.body);
    try {
      final head = <int>[];
      while (head.length < videoSignatureProbeBytes &&
          await iterator.moveNext()) {
        head.addAll(iterator.current);
      }
      if (head.isEmpty) {
        return const GoogleDriveRejectedNonVideo(
          'O arquivo do Google Drive está vazio.',
        );
      }
      if (!_looksLikeVideo(response.contentType, head)) {
        return GoogleDriveRejectedNonVideo(_notVideoReason(response));
      }
      final written = await _workspace.writeVideoStream(
        transfer.tempPath,
        _headThenRest(head, iterator, transfer, response.contentLength),
      );
      return GoogleDriveVideoDownloaded(
        bytesWritten: written,
        confirmedVirusScan: confirmedVirusScan,
        fileName: _fileNameFromDisposition(response.contentDisposition),
      );
    } finally {
      await iterator.cancel();
    }
  }

  Stream<List<int>> _headThenRest(
    List<int> head,
    StreamIterator<List<int>> rest,
    _Transfer transfer,
    int? totalBytes,
  ) async* {
    var received = 0;
    void note(List<int> chunk) {
      if (transfer.cancelToken.isCancelled) {
        throw DownloadCancelled(transfer.cancelToken.reason);
      }
      received += chunk.length;
      if (totalBytes != null && totalBytes > 0) {
        transfer.onProgress(received * 100 ~/ totalBytes);
      }
    }

    note(head);
    yield head;
    while (await rest.moveNext()) {
      note(rest.current);
      yield rest.current;
    }
  }

  bool _looksLikeVideo(String contentType, List<int> head) =>
      isVideoMimeType(contentType) ||
      (isOctetStreamMimeType(contentType) && hasVideoContainerSignature(head));

  String _notVideoReason(DriveHttpResponse response) {
    final reported = response.contentType.trim().isEmpty
        ? 'desconhecido'
        : response.contentType.trim();
    return 'Download cancelado: o link do Google Drive não é um vídeo '
        '(Content-Type: $reported).';
  }

  GoogleDriveRejectedNonVideo _inaccessible(int statusCode) =>
      GoogleDriveRejectedNonVideo(
        'Link do Google Drive inacessível ou privado (HTTP $statusCode).',
      );

  String? _fileNameFromDisposition(String? header) {
    if (header == null) return null;
    for (final part in header.split(';')) {
      final trimmed = part.trim();
      if (trimmed.startsWith('filename=')) {
        return trimmed.substring('filename='.length).replaceAll('"', '').trim();
      }
    }
    return null;
  }
}

class _Transfer {
  const _Transfer(this.tempPath, this.cancelToken, this.onProgress);

  final String tempPath;
  final DownloadCancelToken cancelToken;
  final ProgressCallback onProgress;
}
