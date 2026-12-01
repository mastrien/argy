import 'download_cancel_token.dart';
import 'media_tools_port.dart';

/// Estado de uma busca no Drive que atravessa as tentativas.
class GoogleDriveTransfer {
  GoogleDriveTransfer(this.tempPath, this.cancelToken, this.onProgress);

  final String tempPath;
  final DownloadCancelToken cancelToken;
  final ProgressCallback onProgress;

  /// Há um parcial que pode ser continuado. Só vale para o que esta busca
  /// gravou: um arquivo de outra origem no mesmo caminho nunca é continuado.
  bool hasPartialVideo = false;

  /// O link já se mostrou um vídeo nesta busca. Nunca volta a falso, nem quando
  /// o parcial é descartado.
  bool hasAcceptedVideo = false;
  int? totalBytes;
  String? fileName;
  bool confirmedVirusScan = false;
}
