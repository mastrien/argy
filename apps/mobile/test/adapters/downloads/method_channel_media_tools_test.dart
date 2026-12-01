import 'dart:async';

import 'dart:convert';

import 'package:argy/adapters/downloads/media_tool_output_parsers.dart';
import 'package:argy/adapters/downloads/method_channel_media_tools.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/downloads/media_tool_arguments.dart';
import 'package:argy/domain/media/audio_output_format.dart';
import 'package:argy/services/download_cancel_token.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const AudioConversionSpec _spec = AudioConversionSpec(
  inputVideoPath: '/in.mp4',
  outputAudioPath: '/out.mp3',
  title: 'T',
  author: 'A',
  audioFormat: AudioOutputFormat.mp3,
  bitrateKbps: 128,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('parseYoutubeProbeOutput', () {
    test('playlist vira uma entrada por item', () {
      final output = jsonEncode({
        'entries': [
          {'id': 'a1', 'title': 'Um', 'uploader': 'Canal', 'duration': 61.4},
          {'id': 'b2', 'url': 'https://youtu.be/b2'},
        ],
      });

      final entries = parseYoutubeProbeOutput(output, fallbackUrl: 'https://x');

      expect(entries, hasLength(2));
      expect(entries[0].url, 'https://www.youtube.com/watch?v=a1');
      expect(entries[0].author, 'Canal');
      expect(entries[0].durationSeconds, 61);
      expect(entries[1].url, 'https://youtu.be/b2');
      expect(entries[1].title, 'Vídeo YouTube');
      expect(entries[1].author, 'YouTube');
    });

    test('vídeo único vira uma entrada e playlist vazia é erro', () {
      expect(
        parseYoutubeProbeOutput(
          jsonEncode({'id': 'z', 'title': 'Solo'}),
          fallbackUrl: 'https://x',
        ).single.title,
        'Solo',
      );
      expect(
        () => parseYoutubeProbeOutput(
          jsonEncode({'entries': <Object?>[]}),
          fallbackUrl: 'https://x',
        ),
        throwsA(isA<ArgyToolExecutionError>()),
      );
      expect(
        () => parseYoutubeProbeOutput('não é json', fallbackUrl: 'https://x'),
        throwsA(isA<ArgyToolExecutionError>()),
      );
    });
  });

  test('parseYtDlpDownloadOutput lê o último JSON e deduz a capa', () {
    final output =
        '[download] 50%\n${jsonEncode({'_filename': '/s/temp.mp4', 'title': 'T', 'uploader': 'U', 'duration': 90, 'filesize': 1234})}';

    final downloaded = parseYtDlpDownloadOutput(output, '/s');

    expect(downloaded.videoPath, '/s/temp.mp4');
    expect(downloaded.bytes, 1234);
    expect(downloaded.durationSeconds, 90);
    expect(downloaded.coverJpgPath, '/s/temp.jpg');
    expect(
      () => parseYtDlpDownloadOutput('{"title":"x"}', '/s'),
      throwsA(isA<ArgyToolExecutionError>()),
    );
  });

  test(
    'arquivo final mesclado vem de requested_downloads, não do _filename',
    () {
      final output = jsonEncode({
        '_filename': '/s/temp.f137.mp4',
        'requested_downloads': [
          {'filepath': '/s/temp.mkv'},
        ],
        'title': 'T',
      });

      final downloaded = parseYtDlpDownloadOutput(output, '/s');

      expect(downloaded.videoPath, '/s/temp.mkv');
      expect(downloaded.coverJpgPath, '/s/temp.jpg');
    },
  );

  test('parseFfprobeOutput detecta trilha de vídeo e duração', () {
    final withVideo = parseFfprobeOutput(
      jsonEncode({
        'streams': [
          {'codec_type': 'audio'},
          {'codec_type': 'video'},
        ],
        'format': {'duration': '12.6'},
      }),
    );
    final audioOnly = parseFfprobeOutput(
      jsonEncode({
        'streams': [
          {'codec_type': 'audio'},
        ],
        'format': <String, Object?>{},
      }),
    );

    expect(withVideo.hasVideoStream, isTrue);
    expect(withVideo.durationSeconds, 13);
    expect(audioOnly.hasVideoStream, isFalse);
    expect(audioOnly.durationSeconds, 0);
  });

  group('contrato do canal', () {
    const channel = MethodChannel(mediaToolsChannelName);
    final calls = <MethodCall>[];

    tearDown(() {
      calls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    void mockChannel(Future<Object?> Function(MethodCall call) handler) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) {
            calls.add(call);
            return handler(call);
          });
    }

    test('conversão envia o método e os argumentos do ffmpeg', () async {
      mockChannel((_) async => '');
      final tools = MethodChannelMediaTools();
      const spec = AudioConversionSpec(
        inputVideoPath: '/in.mp4',
        outputAudioPath: '/out.mp3',
        title: 'T',
        author: 'A',
        audioFormat: AudioOutputFormat.mp3,
        bitrateKbps: 128,
      );

      await tools.convertToAudio(
        spec,
        onProgress: (_) {},
        cancelToken: DownloadCancelToken(),
      );

      expect(calls.single.method, 'runFfmpeg');
      final arguments = (calls.single.arguments as Map<Object?, Object?>);
      expect(arguments['arguments'], buildFfmpegAudioConversionArguments(spec));
      expect(arguments['operationId'], 1);
    });

    test('regravar as tags roda o ffmpeg e propaga a falha', () async {
      var fails = false;
      mockChannel((_) async {
        if (fails) throw PlatformException(code: 'x', message: 'sem espaço');
        return '';
      });
      final tools = MethodChannelMediaTools();
      const spec = AudioTagRewriteSpec(
        inputAudioPath: '/a.opus',
        outputAudioPath: '/b.opus',
        title: 'T',
        author: 'A',
        audioFormat: AudioOutputFormat.opus,
      );

      await tools.rewriteAudioTags(spec);

      expect(calls.single.method, 'runFfmpeg');
      final arguments = (calls.single.arguments as Map<Object?, Object?>);
      expect(arguments['arguments'], buildFfmpegTagRewriteArguments(spec));
      fails = true;
      await expectLater(
        tools.rewriteAudioTags(spec),
        throwsA(isA<ArgyToolExecutionError>()),
      );
    });

    test('cancelar o token manda cancelOperation e a chamada falha', () async {
      final pending = Completer<String?>();
      mockChannel((call) async {
        if (call.method == 'runFfmpeg') return pending.future;
        pending.completeError(
          PlatformException(code: 'killed', message: 'morto'),
        );
        return null;
      });
      final token = DownloadCancelToken();
      const spec = AudioConversionSpec(
        inputVideoPath: '/in.mp4',
        outputAudioPath: '/out.mp3',
        title: 'T',
        author: 'A',
        audioFormat: AudioOutputFormat.mp3,
        bitrateKbps: 128,
      );
      final conversion = MethodChannelMediaTools().convertToAudio(
        spec,
        onProgress: (_) {},
        cancelToken: token,
      );
      await pumpEventQueue();

      token.cancel();

      await expectLater(conversion, throwsA(isA<ArgyToolExecutionError>()));
      expect(
        [for (final call in calls) call.method],
        ['runFfmpeg', 'cancelOperation'],
      );
      expect((calls.last.arguments as Map<Object?, Object?>)['operationId'], 1);
    });

    test('token já cancelado não chega a iniciar a operação nativa', () async {
      mockChannel((_) async => '');
      final token = DownloadCancelToken()..cancel();

      await expectLater(
        MethodChannelMediaTools().convertToAudio(
          _spec,
          onProgress: (_) {},
          cancelToken: token,
        ),
        throwsA(isA<ArgyToolExecutionError>()),
      );
      expect(calls, isEmpty);
    });

    test(
      'depois que a operação termina, cancelar o token não manda nada',
      () async {
        mockChannel((_) async => '');
        final token = DownloadCancelToken();
        await MethodChannelMediaTools().convertToAudio(
          _spec,
          onProgress: (_) {},
          cancelToken: token,
        );
        calls.clear();

        token.cancel();
        await pumpEventQueue();

        expect(calls, isEmpty);
      },
    );

    test(
      'o download do YouTube pede progresso explícito, que o modo silencioso apagaria',
      () async {
        mockChannel((_) async => jsonEncode({'_filename': '/s/temp.mp4'}));

        await MethodChannelMediaTools().downloadYoutubeTempVideo(
          'https://youtu.be/x',
          '/s',
          onProgress: (_) {},
          cancelToken: DownloadCancelToken(),
        );

        final arguments =
            (calls.single.arguments as Map<Object?, Object?>)['arguments']!
                as List<Object?>;
        expect(
          arguments,
          containsAll(['--progress', '--newline', '--print-json']),
        );
      },
    );

    test(
      'duas operações com progresso: terminar uma não corta a outra',
      () async {
        final firstDone = Completer<String?>();
        final secondDone = Completer<String?>();
        MockStreamHandlerEventSink? sink;
        var listens = 0;
        var cancels = 0;
        final events = EventChannel(mediaToolsProgressChannelName);
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockStreamHandler(
              events,
              MockStreamHandler.inline(
                onListen: (arguments, eventSink) {
                  listens++;
                  sink = eventSink;
                },
                onCancel: (arguments) => cancels++,
              ),
            );
        addTearDown(
          () => TestDefaultBinaryMessengerBinding
              .instance
              .defaultBinaryMessenger
              .setMockStreamHandler(events, null),
        );
        mockChannel(
          (call) =>
              (call.arguments as Map<Object?, Object?>)['operationId'] == 1
              ? firstDone.future
              : secondDone.future,
        );
        final tools = MethodChannelMediaTools();
        final firstProgress = <int>[];
        final secondProgress = <int>[];
        const spec = _spec;

        final first = tools.convertToAudio(
          spec,
          onProgress: firstProgress.add,
          cancelToken: DownloadCancelToken(),
        );
        final second = tools.convertToAudio(
          spec,
          onProgress: secondProgress.add,
          cancelToken: DownloadCancelToken(),
        );
        await pumpEventQueue();
        sink!.success({'id': 1, 'percent': 20});
        sink!.success({'id': 2, 'percent': 30});
        await pumpEventQueue();

        firstDone.complete('');
        await first;
        sink!.success({'id': 2, 'percent': 80});
        sink!.success({'id': 1, 'percent': 99});
        await pumpEventQueue();
        secondDone.complete('');
        await second;

        expect(listens, 1);
        expect(cancels, 0);
        expect(firstProgress, [20]);
        expect(secondProgress, [30, 80]);
      },
    );

    test('falha nativa vira ArgyToolExecutionError', () async {
      mockChannel(
        (_) async => throw PlatformException(code: 'x', message: 'sem espaço'),
      );

      await expectLater(
        MethodChannelMediaTools().inspectVideo('/v.mp4'),
        throwsA(
          isA<ArgyToolExecutionError>().having(
            (e) => e.message,
            'message',
            contains('sem espaço'),
          ),
        ),
      );
    });

    test('capa por quadro devolve null quando o ffmpeg falha', () async {
      mockChannel((_) async => throw PlatformException(code: 'x'));

      expect(
        await MethodChannelMediaTools().extractFrameCover('/v.mp4', '/c.jpg'),
        isNull,
      );
    });
  });
}
