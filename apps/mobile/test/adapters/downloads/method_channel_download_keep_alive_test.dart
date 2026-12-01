import 'package:argy/adapters/downloads/method_channel_download_keep_alive.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(downloadKeepAliveChannelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];

  void answer(Future<Object?> Function(MethodCall call)? reply) =>
      messenger.setMockMethodCallHandler(channel, reply);

  setUp(calls.clear);
  tearDown(() => answer(null));

  test('envia o aviso no hold e nada no release', () async {
    answer((call) async {
      calls.add(call);
      return null;
    });
    final keepAlive = MethodChannelDownloadKeepAlive();

    await keepAlive.hold(title: 'Título', text: 'Texto');
    await keepAlive.release();

    expect(calls.map((call) => call.method), ['hold', 'release']);
    expect(calls.first.arguments, {'title': 'Título', 'text': 'Texto'});
    expect(calls.last.arguments, isNull);
  });

  test('recusa do Android vira erro tipado com o motivo', () async {
    answer((_) async {
      throw PlatformException(code: 'keep_alive_failed', message: 'recusado');
    });

    await expectLater(
      MethodChannelDownloadKeepAlive().release(),
      throwsA(
        isA<ArgyBackgroundExecutionError>().having(
          (error) => error.message,
          'message',
          contains('recusado'),
        ),
      ),
    );
  });

  test('sem lado nativo, o erro também é tipado', () async {
    await expectLater(
      MethodChannelDownloadKeepAlive().hold(title: 't', text: 'x'),
      throwsA(isA<ArgyBackgroundExecutionError>()),
    );
  });
}
