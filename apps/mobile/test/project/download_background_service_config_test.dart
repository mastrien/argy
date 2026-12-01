import 'package:argy/adapters/downloads/method_channel_download_keep_alive.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/project_file_source.dart';

const String _kotlin = 'android/app/src/main/kotlin/dev/mastrien/argy';

String _functionBody(String source, String name) {
  final start = source.indexOf('fun $name(');
  expect(start, isNonNegative, reason: 'função $name ausente');
  final end = source.indexOf('\n    }\n', start);
  expect(end, isNonNegative, reason: 'fim de $name não encontrado');
  return source.substring(start, end);
}

void main() {
  final manifest = readXmlWithoutComments(
    'android/app/src/main/AndroidManifest.xml',
  );
  final activity = readKotlinWithoutComments('$_kotlin/MainActivity.kt');
  final channel = readKotlinWithoutComments(
    '$_kotlin/downloads/DownloadKeepAliveChannel.kt',
  );
  final service = readKotlinWithoutComments(
    '$_kotlin/downloads/DownloadForegroundService.kt',
  );

  test('manifest declara o serviço de downloads como dataSync privado', () {
    final declaration = RegExp(
      r'<service\s+android:name="\.downloads\.DownloadForegroundService"\s+'
      r'android:foregroundServiceType="dataSync"\s+'
      r'android:exported="false"\s*/>',
    );

    expect(manifest, matches(declaration));
  });

  test('canal e métodos batem com o contrato do Dart', () {
    expect(channel, contains('"$downloadKeepAliveChannelName"'));
    expect(channel, contains('"hold" ->'));
    expect(channel, contains('"release" ->'));
    expect(channel, contains('"title"'));
    expect(channel, contains('"text"'));
    expect(activity, contains('DownloadKeepAliveChannel.attach(this,'));
  });

  test('encerra por comando, sem stopService', () {
    expect(channel, contains('ContextCompat.startForegroundService('));
    expect(_functionBody(channel, 'release'), contains('ACTION_RELEASE'));
    expect(channel, isNot(contains('stopService(')));
  });

  test('segura a CPU e o engine do Flutter, e solta os dois', () {
    final start = _functionBody(service, 'onStartCommand');
    expect(start, contains('showForegroundNotice(intent)'));
    expect(start, contains('keepCpuAwake()'));
    expect(start, contains('keepFlutterEngine()'));
    expect(start, contains('START_NOT_STICKY'));
    expect(
      _functionBody(service, 'keepFlutterEngine'),
      contains('bindService(audioService, engineHolder, BIND_AUTO_CREATE)'),
    );
    expect(service, contains('Intent(this, AudioService::class.java)'));
    final stop = _functionBody(service, 'stopHolding');
    expect(stop, contains('.release()'));
    expect(stop, contains('unbindService(engineHolder)'));
    expect(_functionBody(service, 'onDestroy'), contains('stopHolding()'));
  });

  test('respeita o teto de tempo do dataSync no Android 15', () {
    expect(
      service,
      contains('override fun onTimeout(startId: Int, fgsType: Int)'),
    );
    expect(_functionBody(service, 'onTimeout'), contains('stopSelf()'));
    expect(service, contains('FOREGROUND_SERVICE_TYPE_DATA_SYNC'));
  });
}
