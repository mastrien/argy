import 'package:argy/adapters/downloads/method_channel_media_tools.dart'
    show mediaToolsChannelName, mediaToolsProgressChannelName;
import 'package:flutter_test/flutter_test.dart';

import '../support/project_file_source.dart';

int _indexOfStep(String workflow, String name) {
  final index = workflow.indexOf('- name: $name');
  expect(index, isNonNegative, reason: 'passo "$name" ausente');
  return index;
}

String _stepBlock(String workflow, String name) {
  final start = _indexOfStep(workflow, name);
  final next = workflow.indexOf('\n      - name:', start + 1);
  return workflow.substring(start, next == -1 ? workflow.length : next);
}

void main() {
  final workflow = readYamlWithoutComments(
    '../../.github/workflows/release-mobile.yml',
  );
  final gradle = readKotlinWithoutComments('android/app/build.gradle.kts');
  final activity = readKotlinWithoutComments(
    'android/app/src/main/kotlin/dev/mastrien/argy/MainActivity.kt',
  );

  group('ponte nativa de ferramentas de mídia (youtubedl-android)', () {
    final bridge = readKotlinWithoutComments(
      'android/app/src/main/kotlin/dev/mastrien/argy/tools/NativeMediaToolsBridge.kt',
    );

    test('canais e métodos batem com o contrato do Dart', () {
      expect(bridge, contains('"$mediaToolsChannelName"'));
      expect(bridge, contains('"$mediaToolsProgressChannelName"'));
      for (final method in [
        'runYtDlp',
        'runFfmpeg',
        'runFfprobe',
        'cancelOperation',
      ]) {
        expect(bridge, contains('"$method"'), reason: method);
      }
      expect(activity, contains('NativeMediaToolsBridge.attach('));
      expect(bridge, contains('private constructor('));
      expect(bridge, contains('instance ?: synchronized(this)'));
      expect(
        bridge,
        matches(
          RegExp(
            r'if \(cancelledOperations\.contains\(operationId\)\) \{\s+throw CancellationException',
          ),
        ),
      );
    });

    test('executa os binários do pacote ffmpeg e cancela o processo', () {
      expect(bridge, contains('"libffmpeg.so"'));
      expect(bridge, contains('"libffprobe.so"'));
      expect(
        bridge,
        contains('environment()["LD_LIBRARY_PATH"] = ffmpegLibraryPath()'),
      );
      expect(bridge, contains('destroyProcessById(processIdFor(operationId))'));
      expect(bridge, contains('runningProcesses[operationId]?.destroy()'));
      expect(bridge, contains('FFmpeg.getInstance().init'));
    });

    test('informa o caminho do yt-dlp depois de inicializar a biblioteca', () {
      final start = bridge.indexOf('private fun resolveYtDlpPath');
      final body = bridge.substring(
        start,
        bridge.indexOf('private fun runOperation'),
      );

      expect(bridge, contains('if (call.method == "ytDlpPath")'));
      expect(bridge, contains('executor.execute { resolveYtDlpPath(result) }'));
      expect(body.indexOf('ensureInitialized()'), isNonNegative);
      expect(
        body.indexOf('ensureInitialized()'),
        lessThan(body.indexOf('"youtubedl-android/yt-dlp/yt-dlp"')),
      );
      // A troca é do Dart, que sabe quando não há yt-dlp rodando.
      expect(bridge, isNot(contains('updateYoutubeDL')));
    });

    test('procura as bibliotecas do ffmpeg nos pacotes python e ffmpeg', () {
      expect(
        bridge,
        contains('FFMPEG_LIBRARY_PACKAGES = listOf("python", "ffmpeg")'),
      );
      expect(bridge, contains('FFMPEG_LIBRARY_PACKAGES.joinToString(":")'));
      expect(bridge, contains(r'youtubedl-android/packages/$name/usr/lib'));
    });

    test('release confere as dependências nativas antes de publicar', () {
      final verify = _indexOfStep(workflow, 'Verify ffmpeg native libraries');

      expect(verify, greaterThan(_indexOfStep(workflow, 'Build release APK')));
      expect(
        verify,
        lessThan(
          _indexOfStep(workflow, 'Publish APK and manifest to GitHub Release'),
        ),
      );
      final step = _stepBlock(workflow, 'Verify ffmpeg native libraries');
      expect(
        step.trim().split('\n').map((line) => line.trim()),
        [
          '- name: Verify ffmpeg native libraries',
          'run: python3 tool/verify_apk_native_libraries.py '
              'build/app/outputs/flutter-apk/app-release.apk',
        ],
        reason: 'nada pode ignorar ou pular a falha da verificação',
      );
    });

    test('dependências fixadas e extração das bibliotecas nativas ligada', () {
      for (final module in ['library', 'ffmpeg']) {
        expect(
          gradle,
          contains('"io.github.junkfood02.youtubedl-android:$module:0.18.1"'),
        );
      }
      expect(gradle, contains('useLegacyPackaging = true'));
      expect(gradle, contains('isMinifyEnabled = false'));
      expect(gradle, contains('abiFilters += listOf('));
    });
  });
}
