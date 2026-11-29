import 'dart:io';

import 'package:argy/adapters/downloads/method_channel_media_tools.dart'
    show mediaToolsChannelName, mediaToolsProgressChannelName;
import 'package:argy/adapters/update/method_channel_apk_installer.dart';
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
  final manifest = readXmlWithoutComments(
    'android/app/src/main/AndroidManifest.xml',
  );
  final activity = readKotlinWithoutComments(
    'android/app/src/main/kotlin/dev/mastrien/argy/MainActivity.kt',
  );

  group('workflow release-mobile.yml', () {
    test('dispara só em tags mobile-v e manualmente, separado do Desktop', () {
      expect(workflow, contains('- "mobile-v*.*.*"'));
      expect(workflow, contains('workflow_dispatch:'));
      expect(workflow, isNot(contains('"v*.*.*"')));
      expect(workflow, contains('contents: write'));
    });

    test('format, analyze e testes rodam antes de compilar o APK', () {
      final format = _indexOfStep(workflow, 'Check Dart formatting');
      final analyze = _indexOfStep(
        workflow,
        'Analyze with warnings and infos as errors',
      );
      final tests = _indexOfStep(workflow, 'Run Flutter tests');
      final build = _indexOfStep(workflow, 'Build release APK');

      expect(format, lessThan(analyze));
      expect(analyze, lessThan(tests));
      expect(tests, lessThan(build));
      expect(
        workflow,
        contains('dart format --output=none --set-exit-if-changed .'),
      );
      expect(
        workflow,
        contains('flutter analyze --fatal-infos --fatal-warnings'),
      );
      expect(workflow, contains('flutter pub get --enforce-lockfile'));
    });

    test('presença da chave sai por step output, nunca por if: env.*', () {
      final detect = _stepBlock(workflow, 'Detect signing secret availability');

      expect(detect, contains('id: check-signing'));
      expect(detect, contains('has_key=true'));
      expect(detect, contains('has_key=false'));
      expect(detect, contains(r'$GITHUB_OUTPUT'));
      expect(workflow, isNot(contains('if: env.')));
      expect(workflow, isNot(contains('if: \${{ env.')));
      expect(
        workflow,
        contains("steps.check-signing.outputs.has_key == 'true'"),
      );
    });

    test(
      'tag sem keystore falha; dry-run sem keystore só vale no workflow_dispatch',
      () {
        final require = _stepBlock(
          workflow,
          'Require signing key for tag releases',
        );
        final publish = _stepBlock(
          workflow,
          'Publish APK and manifest to GitHub Release',
        );
        final upload = _stepBlock(
          workflow,
          'Upload dry-run artifacts from workflow_dispatch',
        );

        expect(
          require,
          contains("startsWith(github.ref, 'refs/tags/mobile-v')"),
        );
        expect(require, contains("has_key != 'true'"));
        expect(require, contains('exit 1'));
        expect(
          publish,
          contains("startsWith(github.ref, 'refs/tags/mobile-v')"),
        );
        expect(publish, contains("has_key == 'true'"));
        expect(upload, contains("github.event_name == 'workflow_dispatch'"));
      },
    );

    test(
      'a release mobile nunca vira a latest (o updater do Desktop depende dela)',
      () {
        final publish = _stepBlock(
          workflow,
          'Publish APK and manifest to GitHub Release',
        );
        final desktopConfig = File(
          '../desktop/src-tauri/tauri.conf.json',
        ).readAsStringSync();

        expect(desktopConfig, contains('releases/latest/download/latest.json'));
        expect(publish, contains('make_latest: false'));
      },
    );

    test('barras invertidas das senhas são duplicadas no key.properties', () {
      final write = _stepBlock(workflow, 'Write release keystore');

      expect(write, contains(r'${ANDROID_KEYSTORE_PASSWORD//\\/\\\\}'));
      expect(write, contains(r'${ANDROID_KEY_PASSWORD//\\/\\\\}'));
    });

    test(
      'usa os quatro secrets de assinatura e publica com action-gh-release v2',
      () {
        for (final secret in [
          'ANDROID_KEYSTORE_BASE64',
          'ANDROID_KEYSTORE_PASSWORD',
          'ANDROID_KEY_ALIAS',
          'ANDROID_KEY_PASSWORD',
        ]) {
          expect(workflow, contains('secrets.$secret'), reason: secret);
        }
        expect(workflow, contains('uses: softprops/action-gh-release@v2'));
        expect(workflow, contains('latest-android.json'));
        expect(
          workflow,
          contains('tool/android_update_manifest_generator.dart'),
        );
      },
    );

    test('o keystore só é gravado quando a chave existe', () {
      final write = _stepBlock(workflow, 'Write release keystore');

      expect(write, contains("steps.check-signing.outputs.has_key == 'true'"));
      expect(write, contains('android/key.properties'));
    });

    test('usa a mesma versão do Flutter que o CI', () {
      final ci = readYamlWithoutComments(
        '../../.github/workflows/ci-mobile.yml',
      );
      final version = RegExp(r'flutter-version: (\S+)');

      expect(
        version.firstMatch(workflow)!.group(1),
        version.firstMatch(ci)!.group(1),
      );
    });
  });

  group('assinatura no Gradle', () {
    test(
      'lê key.properties e só assina com a chave de release quando ele existe',
      () {
        expect(gradle, contains('rootProject.file("key.properties")'));
        expect(gradle, contains('if (hasReleaseKeystore)'));
        expect(gradle, contains('signingConfigs.getByName("release")'));
        expect(gradle, contains('signingConfigs.getByName("debug")'));
      },
    );

    test('nenhuma senha ou caminho de chave fica escrito no repositório', () {
      expect(gradle, isNot(contains('storePassword = "')));
      expect(gradle, isNot(contains('keyPassword = "')));
      expect(
        File('android/.gitignore').readAsStringSync(),
        contains('key.properties'),
      );
    });
  });

  group('instalação do APK no Android', () {
    test('permissão de instalar e FileProvider restrito declarados', () {
      expect(manifest, contains('android.permission.REQUEST_INSTALL_PACKAGES'));
      expect(manifest, contains('androidx.core.content.FileProvider'));
      expect(
        manifest,
        contains(r'android:authorities="${applicationId}.fileprovider"'),
      );
      expect(manifest, contains('android:exported="false"'));
      expect(manifest, contains('android:grantUriPermissions="true"'));
      expect(manifest, contains('@xml/file_paths'));
    });

    test('o FileProvider expõe só a pasta de atualizações do cache', () {
      final paths = readXmlWithoutComments(
        'android/app/src/main/res/xml/file_paths.xml',
      );

      expect(
        paths,
        contains('<cache-path name="argy_updates" path="argy_updates/"'),
      );
      expect(paths, isNot(contains('<root-path')));
      expect(paths, isNot(contains('<external-path')));
    });

    test('canal e pasta do lado nativo batem com o Dart', () {
      expect(activity, contains('"$apkInstallerChannelName"'));
      expect(activity, contains('"argy_updates"'));
      expect(activity, contains('File(cacheDir, UPDATES_DIRECTORY)'));
      expect(activity, contains('"application/vnd.android.package-archive"'));
      expect(activity, contains('Intent.FLAG_GRANT_READ_URI_PERMISSION'));
      expect(activity, contains('file.canonicalFile.parentFile == updates'));
      expect(activity, contains(r'"$packageName.fileprovider"'));
      for (final method in [
        'canRequestPackageInstalls',
        'openInstallPermissionSettings',
        'installApk',
      ]) {
        expect(activity, contains('"$method"'), reason: method);
      }
      expect(
        activity,
        contains(
          'apk == null || !isInsideUpdatesDirectory(apk) || !apk.isFile',
        ),
      );
    });
  });

  test('o canal de ferramentas de mídia não colide com o do instalador', () {
    expect(mediaToolsChannelName, isNot(apkInstallerChannelName));
  });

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

  group('sessão de mídia do Android (audio_service)', () {
    test(
      'serviço e receiver declarados, e a activity compartilha o engine',
      () {
        expect(manifest, contains('com.ryanheise.audioservice.AudioService'));
        expect(
          manifest,
          contains('android:foregroundServiceType="mediaPlayback"'),
        );
        expect(manifest, contains('android.media.browse.MediaBrowserService'));
        expect(
          manifest,
          contains('com.ryanheise.audioservice.MediaButtonReceiver'),
        );
        expect(manifest, contains('android.intent.action.MEDIA_BUTTON'));
        expect(
          activity,
          contains('class MainActivity : AudioServiceActivity()'),
        );
        expect(
          activity,
          contains('import com.ryanheise.audioservice.AudioServiceActivity'),
        );
      },
    );

    test('permissões de serviço em primeiro plano de mídia e notificações', () {
      for (final permission in [
        'FOREGROUND_SERVICE',
        'FOREGROUND_SERVICE_MEDIA_PLAYBACK',
        'POST_NOTIFICATIONS',
        'WAKE_LOCK',
      ]) {
        expect(
          manifest,
          contains('android.permission.$permission'),
          reason: permission,
        );
      }
    });
  });
}
