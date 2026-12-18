import 'package:argy/domain/downloads/download_source_detection.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('normaliza variantes de link do YouTube para a mesma chave', () {
    const variants = [
      'https://youtu.be/dQw4w9WgXcQ?si=token123',
      'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
      'https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=PL123&index=4&t=42s',
      'https://music.youtube.com/watch?v=dQw4w9WgXcQ',
      'https://m.youtube.com/watch?v=dQw4w9WgXcQ',
      'https://www.youtube.com/shorts/dQw4w9WgXcQ?feature=share',
      'https://www.youtube.com/embed/dQw4w9WgXcQ',
      'https://www.youtube.com/live/dQw4w9WgXcQ',
      'https://www.youtube.com/v/dQw4w9WgXcQ',
    ];
    for (final url in variants) {
      expect(
        canonicalMediaSourceKey(MediaSourceProvider.youtube, url),
        'youtube:dQw4w9WgXcQ',
        reason: url,
      );
    }
    expect(
      extractYoutubeVideoId('https://www.youtube.com/playlist?list=PL123'),
      isNull,
    );
    expect(
      canonicalMediaSourceKey(
        MediaSourceProvider.youtube,
        'https://drive.google.com/file/d/abc/view',
      ),
      isNull,
    );
  });

  test('normaliza variantes de link do Google Drive para a mesma chave', () {
    const variants = [
      'https://drive.google.com/file/d/abc_123-XYZ/view?usp=sharing',
      'https://drive.google.com/open?id=abc_123-XYZ',
      'https://drive.google.com/uc?id=abc_123-XYZ&export=download',
    ];
    for (final url in variants) {
      expect(
        canonicalMediaSourceKey(MediaSourceProvider.googleDrive, url),
        'google_drive:abc_123-XYZ',
        reason: url,
      );
    }
    expect(
      canonicalMediaSourceKey(
        MediaSourceProvider.googleDrive,
        'https://drive.google.com/drive/my-drive',
      ),
      isNull,
    );
    expect(
      canonicalMediaSourceKey(
        MediaSourceProvider.googleDrive,
        'ftp://drive.google.com/open?id=abc_123-XYZ',
      ),
      isNull,
    );
  });

  test(
    'hasSameCanonicalSource compara links equivalentes do mesmo provedor',
    () {
      expect(
        hasSameCanonicalSource(
          providerA: MediaSourceProvider.youtube,
          urlA: 'https://youtu.be/abc?si=1',
          providerB: MediaSourceProvider.youtube,
          urlB: 'https://www.youtube.com/watch?v=abc&list=PL9',
        ),
        isTrue,
      );
      expect(
        hasSameCanonicalSource(
          providerA: MediaSourceProvider.youtube,
          urlA: 'https://youtu.be/abc',
          providerB: MediaSourceProvider.youtube,
          urlB: 'https://youtu.be/xyz',
        ),
        isFalse,
      );
    },
  );
}
