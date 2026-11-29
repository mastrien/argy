import 'dart:typed_data';

/// Mínimo de bytes lidos de um `application/octet-stream` antes de checar a
/// assinatura: o `RIFF....AVI ` só se decide no 12º byte.
const int videoSignatureProbeBytes = 12;

bool isVideoMimeType(String contentType) =>
    contentType.split(';').first.trim().toLowerCase().startsWith('video/');

bool isOctetStreamMimeType(String contentType) {
  final mime = contentType.split(';').first.trim().toLowerCase();
  return mime == 'application/octet-stream' || mime == 'binary/octet-stream';
}

bool hasVideoContainerSignature(List<int> header) {
  final bytes = Uint8List.fromList(header);
  if (_matches(bytes, 4, 'ftyp'.codeUnits)) return true;
  if (_matches(bytes, 0, const [0x1A, 0x45, 0xDF, 0xA3])) return true;
  if (_matches(bytes, 0, 'RIFF'.codeUnits) &&
      _matches(bytes, 8, 'AVI '.codeUnits)) {
    return true;
  }
  return _matches(bytes, 0, const [0x46, 0x4C, 0x56, 0x01]);
}

bool _matches(Uint8List bytes, int offset, List<int> expected) {
  if (bytes.length < offset + expected.length) return false;
  for (var index = 0; index < expected.length; index++) {
    if (bytes[offset + index] != expected[index]) return false;
  }
  return true;
}
