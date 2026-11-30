import 'dart:io';

import 'package:argy/adapters/downloads/device_yt_dlp_installation.dart';
import 'package:argy/adapters/downloads/method_channel_media_tools.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

const String _abcSha256 =
    'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';

void main() {
  late Directory directory;

  setUp(() => directory = Directory.systemTemp.createTempSync('argy-ytdlp-'));
  tearDown(() => directory.deleteSync(recursive: true));

  group('DeviceYtDlpInstallation', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel(mediaToolsChannelName);
    late String binary;

    DeviceYtDlpInstallation installation() =>
        DeviceYtDlpInstallation(preferences: SharedPreferencesAsync());

    void mockPath(Future<Object?> Function() answer) {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) {
        expect(call.method, 'ytDlpPath');
        return answer();
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    }

    setUp(() {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      binary = '${directory.path}/yt-dlp';
      File(binary).writeAsStringSync('antigo');
    });

    test('troca o arquivo no caminho informado pelo nativo', () async {
      mockPath(() async => binary);
      final staged = '$binary.update';
      File(staged).writeAsStringSync('abc');

      expect(await installation().sha256Of(staged), _abcSha256);
      await installation().replaceBinary(staged);

      expect(File(binary).readAsStringSync(), 'abc');
      expect(File(staged).existsSync(), isFalse);
    });

    test('troca sem arquivo preparado falha e preserva o atual', () async {
      mockPath(() async => binary);

      await expectLater(
        installation().replaceBinary('$binary.update'),
        throwsA(isA<ArgyUpdateError>()),
      );

      expect(File(binary).readAsStringSync(), 'antigo');
    });

    test('descartar apaga o preparado e tolera ausência', () async {
      final staged = '$binary.update';
      File(staged).writeAsStringSync('x');

      await installation().discard(staged);
      await installation().discard(staged);

      expect(File(staged).existsSync(), isFalse);
    });

    test('falha do canal ou caminho vazio vira erro tipado', () async {
      mockPath(() async => throw PlatformException(code: 'x'));
      await expectLater(
        installation().binaryPath(),
        throwsA(isA<ArgyUpdateError>()),
      );

      mockPath(() async => '');
      await expectLater(
        installation().binaryPath(),
        throwsA(isA<ArgyUpdateError>()),
      );
    });

    test('a data da checagem sobrevive a uma nova instância', () async {
      expect(await installation().loadLastCheck(), isNull);
      final moment = DateTime(2026, 11, 29, 23, 16);

      await installation().saveLastCheck(moment);

      expect(await installation().loadLastCheck(), moment);
    });
  });
}
