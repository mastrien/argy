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

// Estes testes só leem o código: garantem as ligações e a ordem das chamadas,
// não o comportamento no Android.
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
  final keeper = readKotlinWithoutComments(
    '$_kotlin/downloads/FlutterEngineKeeper.kt',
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
    expect(
      channel,
      matches(
        RegExp(
          r'catch \(error: RuntimeException\) \{\s+'
          r'result\.error\("keep_alive_failed"',
        ),
      ),
    );
  });

  test(
    'segura o engine antes do serviço e solta mesmo se o comando falhar',
    () {
      final hold = _functionBody(channel, 'hold');
      final keep = hold.indexOf('FlutterEngineKeeper.keep(context)');
      expect(keep, isNonNegative);
      expect(keep, lessThan(hold.indexOf('startForegroundService(')));
      final release = _functionBody(channel, 'release');
      expect(release, contains('ACTION_RELEASE'));
      expect(
        release,
        matches(
          RegExp(r'finally \{\s+FlutterEngineKeeper\.release\(context\)'),
        ),
      );
      expect(channel, isNot(contains('stopService(')));
    },
  );

  test('a ligação ao AudioService é do contexto da aplicação', () {
    final keep = _functionBody(keeper, 'keep');
    expect(keep, contains('context.applicationContext'));
    expect(keep, contains('Intent(app, AudioService::class.java)'));
    expect(keep, contains('"android.media.browse.MediaBrowserService"'));
    expect(
      keep,
      contains(
        'app.bindService(audioService, connection, Context.BIND_AUTO_CREATE)',
      ),
    );
    expect(
      _functionBody(keeper, 'release'),
      contains('context.applicationContext.unbindService(connection)'),
    );
  });

  // Um estado trocado deixaria o próximo lote de downloads sem a ligação.
  test('o estado da ligação acompanha o bind e o unbind', () {
    expect(
      _functionBody(keeper, 'keep'),
      matches(
        RegExp(
          r'^[^\n]*\n\s+if \(isBound\) return\n[\s\S]*'
          r'isBound = app\.bindService\([\s\S]*'
          r'if \(!isBound\) \{\s+app\.unbindService\(connection\)',
        ),
      ),
    );
    expect(
      _functionBody(keeper, 'release'),
      matches(
        RegExp(
          r'if \(!isBound\) return\s+isBound = false\s+'
          r'context\.applicationContext\.unbindService\(connection\)',
        ),
      ),
    );
  });

  // No timeout do Android 15 a fila precisa sobreviver sem o serviço.
  test('parar o serviço nunca solta o engine', () {
    expect(service, isNot(contains('unbindService')));
    expect(service, isNot(contains('FlutterEngineKeeper.release')));
  });

  test('comando que não é hold encerra o serviço', () {
    final start = _functionBody(service, 'onStartCommand');
    expect(
      start,
      matches(
        RegExp(
          r'if \(intent\?\.action != ACTION_HOLD\) \{\s+stopHolding\(\)\s+'
          r'stopSelfResult\(startId\)\s+return START_NOT_STICKY\s+\}',
        ),
      ),
    );
  });

  test('o hold mostra o aviso primeiro, segura a CPU e não é recriado', () {
    final start = _functionBody(service, 'onStartCommand');
    final notice = start.indexOf('showForegroundNotice(intent)');
    expect(notice, isNonNegative);
    expect(notice, lessThan(start.indexOf('keepCpuAwake()')));
    expect(
      start,
      matches(
        RegExp(
          r'catch \(error: RuntimeException\) \{[^}]*stopHolding\(\)\s+'
          r'stopSelf\(\)',
        ),
      ),
    );
    expect(start.trimRight(), endsWith('return START_NOT_STICKY'));
    expect(service, isNot(contains('START_STICKY')));
    // Linha própria: uma condição na frente deixaria de renovar o prazo.
    expect(
      _functionBody(service, 'keepCpuAwake'),
      matches(
        RegExp(r'^\s+lock\.acquire\(MAX_WAKE_LOCK_MS\)', multiLine: true),
      ),
    );
    final stop = _functionBody(service, 'stopHolding');
    expect(stop, contains('.release()'));
    expect(stop, contains('stopForeground(STOP_FOREGROUND_REMOVE)'));
    expect(_functionBody(service, 'onDestroy'), contains('stopHolding()'));
  });

  test('respeita o teto de tempo do dataSync no Android 15', () {
    expect(
      service,
      contains('override fun onTimeout(startId: Int, fgsType: Int)'),
    );
    final timeout = _functionBody(service, 'onTimeout');
    expect(timeout, contains('stopHolding()'));
    expect(timeout, contains('stopSelf()'));
    expect(service, contains('FOREGROUND_SERVICE_TYPE_DATA_SYNC'));
  });
}
