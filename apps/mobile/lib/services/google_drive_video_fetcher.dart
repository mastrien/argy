import 'dart:async';
import 'dart:convert';

import '../domain/downloads/google_drive_confirmation_form.dart';
import '../domain/downloads/video_container_signature.dart';
import 'download_workspace_port.dart';
import 'drive_http_port.dart';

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
  Future<GoogleDriveFetchOutcome> fetch(
    Uri downloadUrl,
    String tempPath,
  ) async {
    final http = _newHttp();
    final first = await http.get(downloadUrl);
    if (!first.isSuccess) return _inaccessible(first.statusCode);
    if (!first.contentType.toLowerCase().startsWith('text/html')) {
      return _validateAndStore(first, tempPath, confirmedVirusScan: false);
    }
    final html = await utf8.decodeStream(first.body);
    final confirmUrl = extractGoogleDriveConfirmationUrl(html, downloadUrl);
    if (confirmUrl == null) {
      return const GoogleDriveRejectedNonVideo(
        'O link do Google Drive exige login ou não aponta para um vídeo público.',
      );
    }
    final confirmed = await http.get(confirmUrl);
    return _validateAndStore(confirmed, tempPath, confirmedVirusScan: true);
  }

  Future<GoogleDriveFetchOutcome> _validateAndStore(
    DriveHttpResponse response,
    String tempPath, {
    required bool confirmedVirusScan,
  }) async {
    if (!response.isSuccess) return _inaccessible(response.statusCode);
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
        tempPath,
        _headThenRest(head, iterator),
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
  ) async* {
    yield head;
    while (await rest.moveNext()) {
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
