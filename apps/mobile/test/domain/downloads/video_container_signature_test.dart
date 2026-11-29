import 'package:argy/domain/downloads/video_container_signature.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('o mínimo de leitura é de 12 bytes', () {
    expect(videoSignatureProbeBytes, 12);
  });

  test('reconhece MP4/MOV, Matroska/WebM, AVI e FLV', () {
    expect(
      hasVideoContainerSignature([0, 0, 0, 0x18, ...'ftypmp42'.codeUnits]),
      isTrue,
    );
    expect(
      hasVideoContainerSignature([0x1A, 0x45, 0xDF, 0xA3, 0x9F, 0, 0, 0]),
      isTrue,
    );
    expect(
      hasVideoContainerSignature([
        ...'RIFF'.codeUnits,
        1,
        2,
        3,
        4,
        ...'AVI '.codeUnits,
      ]),
      isTrue,
    );
    expect(
      hasVideoContainerSignature([0x46, 0x4C, 0x56, 0x01, 0, 0, 0, 0, 0]),
      isTrue,
    );
  });

  test('RIFF que não é AVI (WAV) e cabeçalhos curtos não passam', () {
    expect(
      hasVideoContainerSignature([
        ...'RIFF'.codeUnits,
        1,
        2,
        3,
        4,
        ...'WAVE'.codeUnits,
      ]),
      isFalse,
    );
    expect(
      hasVideoContainerSignature([...'RIFF'.codeUnits, 1, 2, 3, 4]),
      isFalse,
    );
    expect(hasVideoContainerSignature('%PDF-1.7 abc'.codeUnits), isFalse);
    expect(hasVideoContainerSignature(const []), isFalse);
    expect(hasVideoContainerSignature([0, 0, 0, 0x18, 0x66, 0x74]), isFalse);
  });

  test('classifica tipos MIME', () {
    expect(isVideoMimeType('video/mp4; charset=binary'), isTrue);
    expect(isVideoMimeType('VIDEO/WEBM'), isTrue);
    expect(isVideoMimeType('application/pdf'), isFalse);
    expect(isVideoMimeType('text/html'), isFalse);
    expect(isOctetStreamMimeType('application/octet-stream'), isTrue);
    expect(isOctetStreamMimeType('Binary/Octet-Stream; x=y'), isTrue);
    expect(isOctetStreamMimeType('application/pdf'), isFalse);
  });
}
