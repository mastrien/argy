import 'video_container_signature.dart';

const String driveLoginRequiredReason =
    'O link do Google Drive exige login ou não aponta para um vídeo público.';
const String driveEmptyFileReason = 'O arquivo do Google Drive está vazio.';

String driveInaccessibleReason(int statusCode) =>
    'Link do Google Drive inacessível ou privado (HTTP $statusCode).';

String driveNotVideoReason(String contentType) {
  final reported = contentType.trim().isEmpty
      ? 'desconhecido'
      : contentType.trim();
  return 'Download cancelado: o link do Google Drive não é um vídeo '
      '(Content-Type: $reported).';
}

bool isDriveVideoResponse(String contentType, List<int> head) =>
    isVideoMimeType(contentType) ||
    (isOctetStreamMimeType(contentType) && hasVideoContainerSignature(head));

String? fileNameFromContentDisposition(String? header) {
  if (header == null) return null;
  for (final part in header.split(';')) {
    final trimmed = part.trim();
    if (trimmed.startsWith('filename=')) {
      return trimmed.substring('filename='.length).replaceAll('"', '').trim();
    }
  }
  return null;
}
