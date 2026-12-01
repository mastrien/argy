import 'download_cancel_token.dart';
import 'media_tools_port.dart';

/// Estado de uma busca no Drive que atravessa as tentativas.
class GoogleDriveTransfer {
  GoogleDriveTransfer(this.tempPath, this.cancelToken, this.onProgress);

  final String tempPath;
  final DownloadCancelToken cancelToken;
  final ProgressCallback onProgress;

  /// Só é verdadeiro depois que esta busca começou a gravar o vídeo: um arquivo
  /// de outra origem no mesmo caminho nunca é continuado.
  bool hasPartialVideo = false;
  int? totalBytes;
  String? fileName;
  bool confirmedVirusScan = false;
}
