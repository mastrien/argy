import 'package:argy/adapters/downloads/method_channel_media_tools.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/downloads/media_tool_arguments.dart';
import 'package:argy/services/download_cancel_token.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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

  test('computeAudioStreamHash chama runFfmpeg e parseia SHA256', () async {
    final hash = 'AbCdEf01' * 8;
    mockChannel((_) async => 'SHA256=$hash\n');

    final result = await MethodChannelMediaTools().computeAudioStreamHash(
      '/music/faixa.mp3',
      cancelToken: DownloadCancelToken(),
    );

    expect(result, hash.toLowerCase());
    expect(calls.single.method, 'runFfmpeg');
    final args = calls.single.arguments as Map<Object?, Object?>;
    expect(
      args['arguments'],
      buildFfmpegAudioStreamHashArguments('/music/faixa.mp3'),
    );
  });

  test(
    'computeAudioStreamHash propaga erro nativo ou saída inválida',
    () async {
      mockChannel((_) async => 'sem hash');
      await expectLater(
        MethodChannelMediaTools().computeAudioStreamHash('/music/a.mp3'),
        throwsA(isA<ArgyToolExecutionError>()),
      );

      mockChannel(
        (_) async => throw PlatformException(code: 'x', message: 'falhou'),
      );
      await expectLater(
        MethodChannelMediaTools().computeAudioStreamHash('/music/a.mp3'),
        throwsA(isA<ArgyToolExecutionError>()),
      );
    },
  );
}
