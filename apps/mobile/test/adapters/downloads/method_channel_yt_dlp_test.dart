import 'dart:convert';

import 'package:argy/adapters/downloads/method_channel_media_tools.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:argy/services/download_cancel_token.dart';
import 'package:argy/services/yt_dlp_update_ports.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const String _unreachable = 'ERROR: [Errno 101] Network is unreachable';
const String _forbidden =
    'WARNING: aviso útil\nERROR: unable to download: HTTP Error 403';

class _RecordingGuard implements YtDlpRunGuard {
  final List<String> log = [];
  DownloadCancelToken? token;

  @override
  Future<T> run<T>(
    Future<T> Function() execution, {
    DownloadCancelToken? cancelToken,
  }) async {
    token = cancelToken;
    log.add('entra');
    try {
      return await execution();
    } finally {
      log.add('sai');
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(mediaToolsChannelName);
  final sent = <List<String>>[];
  late _RecordingGuard guard;

  setUp(() {
    sent.clear();
    guard = _RecordingGuard();
  });

  void answer(Future<String> Function(int attempt) respond) {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'cancelOperation') return null;
      final arguments = call.arguments as Map<Object?, Object?>;
      sent.add((arguments['arguments']! as List<Object?>).cast<String>());
      guard.log.add(call.method);
      return respond(sent.length);
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  Never fail(String output) =>
      throw PlatformException(code: 'tool_failed', message: output);

  MethodChannelMediaTools tools() => MethodChannelMediaTools(ytDlpRuns: guard);

  final probeJson = jsonEncode({'id': 'a', 'title': 'T'});

  test('o yt-dlp força IPv4, mostra avisos e roda sob o guarda', () async {
    answer((_) async => probeJson);

    await tools().probeYoutubeEntries('https://youtu.be/a');

    expect(sent.single, containsAllInOrder(['-v', '--force-ipv4']));
    expect(sent.single, isNot(contains('--no-warnings')));
    expect(guard.log, ['entra', 'runYtDlp', 'sai']);
  });

  test('o download entrega o token de cancelamento ao guarda', () async {
    answer((_) async => jsonEncode({'_filename': '/s/temp.webm'}));
    final token = DownloadCancelToken();

    await tools().downloadYoutubeTempVideo(
      'u',
      '/s',
      onProgress: (_) {},
      cancelToken: token,
    );

    expect(guard.token, same(token));
    expect(sent.single, contains('--force-ipv4'));
    expect(sent.single, isNot(contains('--no-warnings')));
  });

  test('ffmpeg e ffprobe não passam pelo guarda nem ganham IPv4', () async {
    answer((_) async => '{}');

    await tools().inspectVideo('/v.mp4');

    expect(guard.log, ['runFfprobe']);
    expect(sent.single, isNot(contains('--force-ipv4')));
  });

  test('rede IPv4 inalcançável tenta de novo sem forçar', () async {
    answer((attempt) async => attempt == 1 ? fail(_unreachable) : probeJson);

    final entries = await tools().probeYoutubeEntries('u');

    expect(entries, hasLength(1));
    expect(sent, hasLength(2));
    expect(sent.last, isNot(contains('--force-ipv4')));
    expect(guard.log, ['entra', 'runYtDlp', 'runYtDlp', 'sai']);
  });

  test('a segunda falha é a que aparece, sem terceira tentativa', () async {
    answer((attempt) async => fail(attempt == 1 ? _unreachable : _forbidden));

    await expectLater(
      tools().probeYoutubeEntries('u'),
      throwsA(
        isA<ArgyToolExecutionError>().having(
          (error) => error.message,
          'message',
          contains('HTTP Error 403'),
        ),
      ),
    );
    expect(sent, hasLength(2));
  });

  test('a causa da primeira tentativa continua no diagnóstico', () async {
    answer((attempt) async => fail(attempt == 1 ? _unreachable : _forbidden));

    await expectLater(
      tools().probeYoutubeEntries('u'),
      throwsA(
        isA<ArgyToolExecutionError>().having(
          (error) => error.diagnostics.first,
          'primeiro diagnóstico',
          'Com --force-ipv4: Falha em runYtDlp: $_unreachable',
        ),
      ),
    );
  });

  test('outras falhas não repetem e saem resumidas com diagnóstico', () async {
    answer((_) async => fail(_forbidden));

    await expectLater(
      tools().probeYoutubeEntries('u'),
      throwsA(
        isA<ArgyToolExecutionError>()
            .having(
              (error) => error.message,
              'message',
              'Falha em runYtDlp: ERROR: unable to download: HTTP Error 403',
            )
            .having((error) => error.diagnostics, 'diagnostics', [
              'WARNING: aviso útil',
              'ERROR: unable to download: HTTP Error 403',
            ]),
      ),
    );
    expect(sent, hasLength(1));
  });

  test('cancelado não tenta de novo sem IPv4', () async {
    final token = DownloadCancelToken();
    answer((_) async {
      token.cancel();
      fail(_unreachable);
    });

    await expectLater(
      tools().downloadYoutubeTempVideo(
        'u',
        '/s',
        onProgress: (_) {},
        cancelToken: token,
      ),
      throwsA(isA<ArgyToolExecutionError>()),
    );
    expect(sent, hasLength(1));
  });

  test('erro do ffmpeg continua inteiro na mensagem', () async {
    answer((_) async => fail('Invalid data found'));

    await expectLater(
      tools().inspectVideo('/v'),
      throwsA(
        isA<ArgyToolExecutionError>().having(
          (error) => error.message,
          'message',
          'Falha em runFfprobe: Invalid data found',
        ),
      ),
    );
  });
}
