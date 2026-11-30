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

  test('parâmetros sensíveis somem mesmo em URL curta ou relativa', () {
    for (final line in [
      'ERROR: https://host.example?ip=203.0.113.7&sig=abc',
      'ERROR: https://x.example/s?key=SEGREDO',
      'ERROR: url: /videoplayback?expire=17&ip=203.0.113.7&lsig=abc',
      'ERROR: /videoplayback/ip/203.0.113.7/sig/abc',
    ]) {
      final summary = summarizeYtDlpFailure(line).summary;

      for (final secret in ['203.0.113.7', 'abc', 'SEGREDO']) {
        expect(summary, isNot(contains(secret)), reason: line);
      }
    }
    expect(
      summarizeYtDlpFailure('ERROR: https://youtube.com/watch?v=abc').summary,
      contains('watch?v=abc'),
    );
  });

  test('aviso de rede já superado não justifica largar o IPv4', () {
    expect(
      isUnreachableNetworkFailure(
        'WARNING: <urlopen error [Errno 101] Network is unreachable>. '
        'Retrying (1/3)...\n'
        'ERROR: unable to download video data: HTTP Error 403: Forbidden',
      ),
      isFalse,
    );
    expect(isUnreachableNetworkFailure('Network is unreachable'), isFalse);
  });

  test('só falha de rede inalcançável justifica largar o IPv4', () {
    for (final output in [
      'ERROR: [Errno 101] Network is unreachable',
      'ERROR: <urlopen error [Errno 113] No route to host>',
      'ERROR: Cannot assign requested address',
      'ERROR: [youtube] a: Unable to download webpage: No remote IPv4 '
          'addresses available for connect. Can\'t use "0.0.0.0" as source address',
    ]) {
      expect(isUnreachableNetworkFailure(output), isTrue, reason: output);
    }
    for (final output in [
      'ERROR: unable to download video data: HTTP Error 403: Forbidden',
      'ERROR: Requested format is not available',
      'ERROR: The read operation timed out',
      'ERROR: Video unavailable',
      'ERROR: [Errno 7] No address associated with hostname',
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
