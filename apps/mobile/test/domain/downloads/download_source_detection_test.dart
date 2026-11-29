import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/downloads/download_source_detection.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('detectDownloadSourceProvider', () {
    test('reconhece YouTube e Google Drive', () {
      for (final url in [
        'https://youtu.be/abc',
        'https://www.youtube.com/watch?v=abc',
        'https://youtube.com/playlist?list=PL1',
        'https://music.youtube.com/watch?v=abc',
      ]) {
        expect(detectDownloadSourceProvider(url), MediaSourceProvider.youtube);
      }
      for (final url in [
        'https://drive.google.com/file/d/abc/view',
        'https://docs.google.com/uc?id=abc',
      ]) {
        expect(
          detectDownloadSourceProvider(url),
          MediaSourceProvider.googleDrive,
        );
      }
    });

    test('recusa hosts parecidos, esquemas não HTTP e lixo', () {
      for (final url in [
        'https://notyoutube.com/watch?v=1',
        'https://youtube.com.evil.example/watch',
        'https://evildrive.google.com.example/file/d/a/view',
        'ftp://youtube.com/video',
        'file:///sdcard/video.mp4',
        'javascript:alert(1)',
        'não é url',
        '',
      ]) {
        expect(
          () => detectDownloadSourceProvider(url),
          throwsA(isA<ArgyInvalidInputError>()),
          reason: url,
        );
      }
    });

    test('aceita espaços ao redor e host em maiúsculas', () {
      expect(
        detectDownloadSourceProvider('  https://YouTu.be/abc  '),
        MediaSourceProvider.youtube,
      );
    });
  });

  group('extractGoogleDriveFileId', () {
    test('lê o id de /file/d/<id>/ e de ?id=', () {
      expect(
        extractGoogleDriveFileId(
          'https://drive.google.com/file/d/abc_123-XYZ/view?usp=sharing',
        ),
        'abc_123-XYZ',
      );
      expect(
        extractGoogleDriveFileId('https://drive.google.com/open?id=file999'),
        'file999',
      );
      expect(
        extractGoogleDriveFileId(
          'https://docs.google.com/uc?id=zz-9&export=download',
        ),
        'zz-9',
      );
    });

    test('rejeita traversal, caracteres inválidos e links sem id', () {
      for (final url in [
        'https://drive.google.com/open?id=a%2F..%2Fx',
        'https://drive.google.com/open?id=a.b',
        'https://drive.google.com/open?id=a%20b',
        'https://drive.google.com/file/d/..%2Fetc/view',
        'https://drive.google.com/drive/my-drive',
        'https://drive.google.com/open?id=',
        'https://youtube.com/watch?v=1',
      ]) {
        expect(
          () => extractGoogleDriveFileId(url),
          throwsA(isA<ArgyInvalidInputError>()),
          reason: url,
        );
      }
    });
  });
}
