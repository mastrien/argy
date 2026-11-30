import 'package:argy/domain/downloads/yt_dlp_checksums.dart';
import 'package:argy/domain/downloads/yt_dlp_diagnostics.dart';
import 'package:flutter_test/flutter_test.dart';

const String _verboseOutput = '''
[debug] Command-line config: ['-v']
[debug] yt-dlp version stable@2025.11.12 from yt-dlp/yt-dlp (zip)
[debug] JS runtimes: quickjs-2025-04-26
[debug] Loaded 1844 extractors
WARNING: Your yt-dlp version (2025.11.12) is older than 90 days!
[youtube] x: Downloading webpage
[debug] Invoking http downloader on "https://rr4.googlevideo.com/videoplayback?expire=1&ip=203.0.113.7&sig=abcdef"
ERROR: unable to download video data: HTTP Error 403: Forbidden
Traceback (most recent call last):
yt_dlp.networking.exceptions.HTTPError: HTTP Error 403: Forbidden
''';

void main() {
  group('summarizeYtDlpFailure', () {
    test('resume na linha ERROR e guarda só o que explica a falha', () {
      final report = summarizeYtDlpFailure(_verboseOutput);

      expect(
        report.summary,
        'ERROR: unable to download video data: HTTP Error 403: Forbidden',
      );
      expect(report.details, [
        '[debug] yt-dlp version stable@2025.11.12 from yt-dlp/yt-dlp (zip)',
        '[debug] JS runtimes: quickjs-2025-04-26',
        'WARNING: Your yt-dlp version (2025.11.12) is older than 90 days!',
        report.summary,
      ]);
    });

    test('endereços longos perdem tokens e IP', () {
      final report = summarizeYtDlpFailure(
        'ERROR: HTTP 403 em https://rr4.googlevideo.com/videoplayback?'
        'ip=203.0.113.7&sig=abcdef para o link https://youtu.be/curto',
      );

      expect(report.summary, contains('https://rr4.googlevideo.com/…'));
      expect(report.summary, isNot(contains('203.0.113.7')));
      expect(report.summary, contains('https://youtu.be/curto'));
    });

    test('sem linha ERROR usa a última; saída vazia tem texto próprio', () {
      expect(summarizeYtDlpFailure('a\nmorreu\n\n').summary, 'morreu');
      expect(summarizeYtDlpFailure(' \n').summary, 'erro sem mensagem');
    });

    test('limita as linhas, mantendo a versão e as mais recentes', () {
      final report = summarizeYtDlpFailure(
        [
          '[debug] yt-dlp version X',
          for (var i = 0; i < 40; i++) 'WARNING: aviso $i',
          'ERROR: fim ${'z' * 900}',
        ].join('\n'),
      );

      expect(report.details, hasLength(20));
      expect(report.details.first, '[debug] yt-dlp version X');
      expect(report.details, contains('WARNING: aviso 39'));
      expect(report.details, isNot(contains('WARNING: aviso 0')));
      expect(report.summary.length, 301);
    });
  });

  test('só falha de rede inalcançável justifica largar o IPv4', () {
    for (final output in [
      'ERROR: [Errno 101] Network is unreachable',
      'ERROR: <urlopen error [Errno 113] No route to host>',
      'ERROR: Cannot assign requested address',
      'ERROR: [Errno 7] No address associated with hostname',
    ]) {
      expect(isUnreachableNetworkFailure(output), isTrue, reason: output);
    }
    for (final output in [
      'ERROR: unable to download video data: HTTP Error 403: Forbidden',
      'ERROR: Requested format is not available',
      'ERROR: The read operation timed out',
      'ERROR: Video unavailable',
    ]) {
      expect(isUnreachableNetworkFailure(output), isFalse, reason: output);
    }
  });

  test('checksum é o da linha do zipapp, não de outro arquivo', () {
    final sums =
        '${'1' * 64}  yt-dlp.exe\r\n${'A' * 64}  yt-dlp\r\n'
        '${'2' * 64}  yt-dlp.tar.gz\r\n';

    expect(findSha256Checksum(sums), 'a' * 64);
    expect(findSha256Checksum('${'1' * 64}  yt-dlp_linux'), isNull);
    expect(findSha256Checksum('curto  yt-dlp'), isNull);
    expect(findSha256Checksum('<html>erro</html>'), isNull);
  });
}
