import 'dart:async';

import 'package:argy/domain/argy_error.dart';
import 'package:argy/services/download_cancel_token.dart';
import 'package:argy/services/yt_dlp_update_coordinator.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_yt_dlp_update_ports.dart';

void main() {
  late FakeYtDlpRelease release;
  late FakeYtDlpInstallation installation;
  var now = DateTime(2026, 11, 29, 12);

  setUp(() {
    now = DateTime(2026, 11, 29, 12);
    installation = FakeYtDlpInstallation();
    release = FakeYtDlpRelease(installation);
  });

  YtDlpUpdateCoordinator coordinator({
    Duration maxWait = const Duration(seconds: 45),
  }) => YtDlpUpdateCoordinator(
    source: release,
    installation: installation,
    clock: () => now,
    maxWait: maxWait,
  );

  Future<String> runOnce(YtDlpUpdateCoordinator subject) =>
      subject.run(() async => installation.installedContent);

  test('a primeira execução já usa a versão nova, conferida', () async {
    expect(await runOnce(coordinator()), 'novo');

    expect(installation.operations, ['replace', 'saveLastCheck']);
    expect(installation.lastCheck, now);
  });

  test('versão já instalada não é baixada de novo', () async {
    installation.installedContent = 'novo';

    await runOnce(coordinator());

    expect(release.binaryDownloads, 0);
    expect(installation.lastCheck, now);
  });

  test('só volta a consultar depois de 24 h', () async {
    final subject = coordinator();
    await runOnce(subject);

    now = now.add(const Duration(hours: 23, minutes: 59));
    await runOnce(subject);
    expect(release.checksumFetches, 1);

    now = now.add(const Duration(minutes: 1));
    await runOnce(subject);
    expect(release.checksumFetches, 2);
  });

  test('data de checagem no futuro não adia a consulta', () async {
    installation.lastCheck = now.add(const Duration(days: 30));

    await runOnce(coordinator());

    expect(release.checksumFetches, 1);
  });

  test('SHA-256 divergente descarta o download e mantém o atual', () async {
    release.binaryContent = 'adulterado';

    expect(await runOnce(coordinator()), 'antigo');

    expect(installation.operations, ['discard']);
    expect(installation.files, isNot(contains(endsWith('.update'))));
    expect(installation.lastCheck, isNull);
  });

  test('release sem checksum do yt-dlp não instala nada', () async {
    release.checksums = '${'a' * 64}  yt-dlp.exe\n';

    expect(await runOnce(coordinator()), 'antigo');

    expect(release.binaryDownloads, 0);
  });

  test('download que falha no meio é descartado e o app segue', () async {
    release.downloadError = const ArgyUpdateError('caiu');

    expect(await runOnce(coordinator()), 'antigo');

    expect(installation.operations, ['discard']);
  });

  test('falha só é tentada de novo depois de 15 minutos', () async {
    release.checksumError = const ArgyUpdateError('sem rede');
    final subject = coordinator();
    await runOnce(subject);

    now = now.add(const Duration(minutes: 14));
    await runOnce(subject);
    expect(release.checksumFetches, 1);

    now = now.add(const Duration(minutes: 1));
    release.checksumError = null;
    expect(await runOnce(subject), 'novo');
  });

  test('falha na troca mantém o antigo e não quebra a execução', () async {
    installation.replaceError = const ArgyUpdateError('disco cheio');

    expect(await runOnce(coordinator()), 'antigo');

    expect(installation.lastCheck, isNull);
  });

  test('nunca troca o arquivo com um yt-dlp rodando', () async {
    release.downloadGate = Completer<void>();
    final subject = coordinator(maxWait: Duration.zero);
    final longRun = Completer<void>();
    final first = subject.run(() async {
      await longRun.future;
      return installation.installedContent;
    });
    await pumpEventQueue();

    // O download termina com a primeira execução ainda ativa.
    release.downloadGate!.complete();
    await pumpEventQueue();
    final second = await runOnce(subject);

    expect(second, 'antigo');
    expect(installation.operations, isEmpty);

    longRun.complete();
    expect(await first, 'antigo');
    expect(await runOnce(subject), 'novo');
  });

  test('com a troca pendente, o arquivo conferido não é reescrito', () async {
    final subject = coordinator(maxWait: Duration.zero);
    release.downloadGate = Completer<void>();
    final longRun = Completer<void>();
    final first = subject.run(() => longRun.future);
    await pumpEventQueue();
    release.downloadGate!.complete();
    await pumpEventQueue();

    // Outro download, se começasse agora, ficaria parado no meio do arquivo.
    release.downloadGate = Completer<void>();
    await runOnce(subject);
    await pumpEventQueue();
    expect(release.binaryDownloads, 1);

    longRun.complete();
    await first;
    expect(await runOnce(subject), 'novo');
  });

  test('troca que lança de forma síncrona não prende o coordenador', () async {
    installation.throwsSynchronously = true;

    final result = await runOnce(
      coordinator(),
    ).timeout(const Duration(seconds: 2));

    expect(result, 'antigo');
  });

  test('nenhuma execução começa durante a troca', () async {
    installation.replaceGate = Completer<void>();
    final subject = coordinator();
    final started = <String>[];
    Future<void> tracked() =>
        subject.run(() async => started.add(installation.installedContent));

    final first = tracked();
    await pumpEventQueue();
    final second = tracked();
    await pumpEventQueue();
    expect(started, isEmpty);

    installation.replaceGate!.complete();
    await Future.wait([first, second]);

    expect(started, ['novo', 'novo']);
    expect(installation.replaceCount, 1);
  });

  test('execuções simultâneas dividem uma única preparação', () async {
    release.downloadGate = Completer<void>();
    final subject = coordinator();
    final runs = [runOnce(subject), runOnce(subject)];
    await pumpEventQueue();

    release.downloadGate!.complete();

    expect(await Future.wait(runs), ['novo', 'novo']);
    expect(release.binaryDownloads, 1);
  });

  test('preparação travada segura só até o prazo, contado do início', () async {
    release.downloadGate = Completer<void>();
    final subject = coordinator(maxWait: const Duration(milliseconds: 80));

    expect(await runOnce(subject), 'antigo');

    now = now.add(const Duration(milliseconds: 80));
    final watch = Stopwatch()..start();
    expect(await runOnce(subject), 'antigo');
    expect(watch.elapsedMilliseconds, lessThan(60));
  });

  test('cancelar libera a espera pela atualização na hora', () async {
    release.downloadGate = Completer<void>();
    final token = DownloadCancelToken();
    var executed = false;
    final run = coordinator().run(
      () async => executed = true,
      cancelToken: token,
    );
    await pumpEventQueue();
    expect(executed, isFalse);

    token.cancel();
    await run.timeout(const Duration(seconds: 2));

    expect(executed, isTrue);
  });

  test('execução que falha não impede a próxima troca', () async {
    release.checksumError = const ArgyUpdateError('sem rede');
    final subject = coordinator();
    await expectLater(
      subject.run<void>(() async => throw const ArgyToolExecutionError('x')),
      throwsA(isA<ArgyToolExecutionError>()),
    );

    release.checksumError = null;
    now = now.add(ytDlpRetryAfterFailure);

    expect(await runOnce(subject), 'novo');
  });
}
