import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/update/android_update_manifest.dart';
import 'package:argy/domain/update/apk_download_progress.dart';
import 'package:argy/domain/update/github_release_selection.dart';
import 'package:flutter_test/flutter_test.dart';

const String _sha =
    'BA7816BF8F01CFEA414140DE5DAE2223B00361A396177A9CB410FF61F20015AD';

Map<String, Object?> _valid() => {
  'version': '0.2.0',
  'notes': 'Melhorias',
  'pub_date': '2026-11-29T00:00:00Z',
  'apk_url':
      'https://github.com/mastrien/argy/releases/download/mobile-v0.2.0/argy.apk',
  'sha256': _sha,
};

void main() {
  group('AndroidUpdateManifest.parse', () {
    test('lê todos os campos e normaliza o sha256 para minúsculas', () {
      final manifest = AndroidUpdateManifest.parse(_valid());

      expect(manifest.version, '0.2.0');
      expect(manifest.notes, 'Melhorias');
      expect(manifest.publishedAt, '2026-11-29T00:00:00Z');
      expect(manifest.apkUrl.host, 'github.com');
      expect(manifest.sha256, _sha.toLowerCase());
    });

    test('notes e pub_date são opcionais', () {
      final json = _valid()
        ..remove('notes')
        ..remove('pub_date');

      final manifest = AndroidUpdateManifest.parse(json);

      expect(manifest.notes, isNull);
      expect(manifest.publishedAt, isNull);
    });

    test('rejeita campo ausente, vazio ou de tipo errado', () {
      for (final key in ['version', 'apk_url', 'sha256']) {
        for (final value in [null, '', '   ', 3]) {
          final json = _valid()..[key] = value;
          expect(
            () => AndroidUpdateManifest.parse(json),
            throwsA(isA<ArgyUpdateError>()),
            reason: '$key=$value',
          );
        }
      }
    });

    test(
      'rejeita versão inválida, URL que não é HTTPS e sha256 malformado',
      () {
        final invalid = <Map<String, Object?>>[
          _valid()..['version'] = 'latest',
          _valid()..['apk_url'] = 'http://example.com/a.apk',
          _valid()..['apk_url'] = 'file:///sdcard/a.apk',
          _valid()..['apk_url'] = 'https:///sem-host.apk',
          _valid()..['sha256'] = 'abc123',
          _valid()..['sha256'] = 'z' * 64,
          _valid()..['sha256'] = 'a' * 63,
        ];
        for (final json in invalid) {
          expect(
            () => AndroidUpdateManifest.parse(json),
            throwsA(isA<ArgyUpdateError>()),
            reason: '$json',
          );
        }
      },
    );
  });

  test('isValidSha256Hex aceita só 64 dígitos hexadecimais minúsculos', () {
    expect(isValidSha256Hex('a' * 64), isTrue);
    expect(isValidSha256Hex('A' * 64), isFalse);
    expect(isValidSha256Hex('a' * 65), isFalse);
    expect(isValidSha256Hex(''), isFalse);
  });

  group('computeApkDownloadPercent', () {
    test('é limitado a 0..100 e zero sem total', () {
      expect(computeApkDownloadPercent(50, 200), 25);
      expect(computeApkDownloadPercent(1, 3), 33);
      expect(computeApkDownloadPercent(300, 200), 100);
      expect(computeApkDownloadPercent(0, 200), 0);
      expect(computeApkDownloadPercent(-5, 200), 0);
      expect(computeApkDownloadPercent(50, null), 0);
      expect(computeApkDownloadPercent(50, 0), 0);
    });
  });

  group('selectAndroidManifestUrl', () {
    Map<String, Object?> release(
      String tag, {
      String published = '2026-01-01T00:00:00Z',
      bool draft = false,
      bool prerelease = false,
      String assetName = 'latest-android.json',
      String? url,
    }) => {
      'tag_name': tag,
      'published_at': published,
      'draft': draft,
      'prerelease': prerelease,
      'assets': [
        {'name': 'argy.apk', 'browser_download_url': 'https://x/argy.apk'},
        {
          'name': assetName,
          'browser_download_url': url ?? 'https://x/$tag/latest-android.json',
        },
      ],
    };

    test('escolhe a release mobile mais recente, ignorando as do Desktop', () {
      final url = selectAndroidManifestUrl([
        release('v0.9.0', published: '2026-12-01T00:00:00Z'),
        release('mobile-v0.1.0', published: '2026-02-01T00:00:00Z'),
        release('mobile-v0.2.0', published: '2026-03-01T00:00:00Z'),
      ]);

      expect(url.toString(), 'https://x/mobile-v0.2.0/latest-android.json');
    });

    test('ignora rascunho, pré-release, sem o asset e URL não HTTPS', () {
      expect(
        selectAndroidManifestUrl([
          release('mobile-v0.3.0', draft: true),
          release('mobile-v0.3.1', prerelease: true),
          release('mobile-v0.3.2', assetName: 'outro.json'),
          release('mobile-v0.3.3', url: 'http://x/latest-android.json'),
        ]),
        isNull,
      );
    });

    test(
      'lista vazia, entradas inválidas e releases só do Desktop dão null',
      () {
        expect(selectAndroidManifestUrl(const []), isNull);
        expect(selectAndroidManifestUrl(['lixo', 3, null]), isNull);
        expect(selectAndroidManifestUrl([release('v1.0.0')]), isNull);
      },
    );
  });
}
