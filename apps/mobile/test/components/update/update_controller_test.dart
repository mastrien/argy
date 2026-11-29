import 'dart:async';

import 'package:argy/components/update/update_controller.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:argy/services/update_ports.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_update_ports.dart';

void main() {
  late UpdateRig rig;

  setUp(() => rig = UpdateRig());

  group('verificação silenciosa no startup', () {
    test('versão mais nova vira "disponível" e mostra o banner', () async {
      rig.source.manifest = sampleManifest(version: '0.2.0');

      await rig.controller.checkOnStartup();

      expect(rig.controller.phase, UpdatePhase.available);
      expect(rig.controller.shouldShowBanner, isTrue);
      expect(rig.controller.manifest!.version, '0.2.0');
    });

    test(
      'mesma versão, versão mais velha ou sem release: nada aparece',
      () async {
        for (final manifest in [
          sampleManifest(version: '0.1.0'),
          sampleManifest(version: '0.0.9'),
          null,
        ]) {
          rig.source.manifest = manifest;

          await rig.controller.checkOnStartup();

          expect(rig.controller.phase, UpdatePhase.idle);
          expect(rig.controller.shouldShowBanner, isFalse);
        }
      },
    );

    test('falha de rede é silenciosa no startup', () async {
      rig.source.error = updateFailure('sem rede');

      await rig.controller.checkOnStartup();

      expect(rig.controller.phase, UpdatePhase.idle);
      expect(rig.controller.errorMessage, isNull);
      expect(rig.controller.shouldShowBanner, isFalse);
    });
  });

  group('verificação manual', () {
    test('sem novidade informa que está atualizado', () async {
      rig.source.manifest = sampleManifest(version: '0.1.0');

      await rig.controller.checkManually();

      expect(rig.controller.phase, UpdatePhase.upToDate);
      expect(rig.controller.shouldShowBanner, isFalse);
    });

    test('falha de rede aparece como erro com a mensagem', () async {
      rig.source.error = updateFailure('sem rede');

      await rig.controller.checkManually();

      expect(rig.controller.phase, UpdatePhase.error);
      expect(rig.controller.errorMessage, 'sem rede');
      expect(rig.controller.shouldShowBanner, isTrue);
    });

    test(
      'depois de dispensar o aviso, checar de novo o mostra outra vez',
      () async {
        rig.source.manifest = sampleManifest();
        await rig.controller.checkOnStartup();
        rig.controller.dismiss();
        expect(rig.controller.shouldShowBanner, isFalse);

        await rig.controller.checkManually();

        expect(rig.controller.shouldShowBanner, isTrue);
      },
    );

    test(
      'não inicia outra verificação enquanto uma está em andamento',
      () async {
        rig.source.manifest = sampleManifest();
        final first = rig.controller.checkManually();
        final second = rig.controller.checkManually();
        await Future.wait([first, second]);

        expect(rig.source.calls, 1);
      },
    );
  });

  group('atualizar', () {
    setUp(() async {
      rig.source.manifest = sampleManifest();
      await rig.controller.checkOnStartup();
    });

    test(
      'baixa, confere o checksum e chama o instalador com o arquivo',
      () async {
        final phases = <UpdatePhase>[];
        rig.controller.addListener(() => phases.add(rig.controller.phase));

        await rig.controller.startUpdate();

        expect(rig.downloader.downloads, 1);
        expect(rig.installer.installed, ['/cache/argy-update.apk']);
        expect(phases.toSet().toList(), [
          UpdatePhase.downloading,
          UpdatePhase.verifying,
          UpdatePhase.installing,
          UpdatePhase.idle,
        ]);
      },
    );

    test('o progresso do download vira porcentagem', () async {
      rig.downloader
        ..progress = const [(25, 100)]
        ..gate = Completer<void>();

      final updating = rig.controller.startUpdate();
      await pumpEventQueue();

      expect(rig.controller.phase, UpdatePhase.downloading);
      expect(rig.controller.progressPercent, 25);
      rig.downloader.gate!.complete();
      await updating;
    });

    test(
      'checksum divergente apaga o APK, não instala e mostra erro',
      () async {
        rig.checksum.digest = 'f' * 64;

        await rig.controller.startUpdate();

        expect(rig.installer.installed, isEmpty);
        expect(rig.downloader.deleted, ['/cache/argy-update.apk']);
        expect(rig.controller.phase, UpdatePhase.error);
        expect(rig.controller.errorMessage, contains('checksum'));
      },
    );

    test('compara o checksum sem diferenciar maiúsculas', () async {
      rig.checksum.digest = goodSha256.toUpperCase();

      await rig.controller.startUpdate();

      expect(rig.installer.installed, hasLength(1));
    });

    test('sem permissão de instalar, espera o usuário autorizar', () async {
      rig.installer.permission = ApkInstallPermission.needsUserAuthorization;

      await rig.controller.startUpdate();

      expect(rig.controller.phase, UpdatePhase.awaitingInstallPermission);
      expect(rig.installer.installed, isEmpty);
      expect(rig.controller.shouldShowBanner, isTrue);

      await rig.controller.openInstallPermissionSettings();
      expect(rig.installer.settingsOpened, 1);

      rig.installer.permission = ApkInstallPermission.granted;
      await rig.controller.continueAfterPermission();

      expect(rig.installer.installed, ['/cache/argy-update.apk']);
      expect(rig.downloader.downloads, 1);
    });

    test('continuar sem ter autorizado mantém a espera', () async {
      rig.installer.permission = ApkInstallPermission.needsUserAuthorization;
      await rig.controller.startUpdate();

      await rig.controller.continueAfterPermission();

      expect(rig.controller.phase, UpdatePhase.awaitingInstallPermission);
      expect(rig.installer.installed, isEmpty);
    });

    test(
      'falha de download vira erro e tentar de novo baixa outra vez',
      () async {
        rig.downloader.error = updateFailure('sem espaço');
        await rig.controller.startUpdate();
        expect(rig.controller.phase, UpdatePhase.error);
        expect(rig.controller.errorMessage, 'sem espaço');

        rig.downloader.error = null;
        await rig.controller.retry();

        expect(rig.downloader.downloads, 2);
        expect(rig.installer.installed, hasLength(1));
        expect(rig.controller.errorMessage, isNull);
      },
    );

    test('erro do instalador vira erro explicado', () async {
      rig.installer.installError = const ArgyUpdateError('instalador ausente');

      await rig.controller.startUpdate();

      expect(rig.controller.phase, UpdatePhase.error);
      expect(rig.controller.errorMessage, 'instalador ausente');
    });

    test('toques repetidos em Atualizar não baixam duas vezes', () async {
      rig.downloader.gate = Completer<void>();

      final first = rig.controller.startUpdate();
      await pumpEventQueue();
      await rig.controller.startUpdate();
      rig.downloader.gate!.complete();
      await first;

      expect(rig.downloader.downloads, 1);
    });
  });

  test('retry sem manifesto refaz a verificação', () async {
    rig.source.error = updateFailure('sem rede');
    await rig.controller.checkManually();
    rig.source
      ..error = null
      ..manifest = sampleManifest();

    await rig.controller.retry();

    expect(rig.controller.phase, UpdatePhase.available);
  });

  test('startUpdate sem atualização disponível não faz nada', () async {
    await rig.controller.startUpdate();

    expect(rig.downloader.downloads, 0);
  });

  group('proteção contra toques repetidos em cada fase', () {
    setUp(() async {
      rig.source.manifest = sampleManifest();
      await rig.controller.checkOnStartup();
    });

    test('durante a verificação do checksum', () async {
      rig.checksum.gate = Completer<void>();

      final first = rig.controller.startUpdate();
      await pumpEventQueue();
      expect(rig.controller.phase, UpdatePhase.verifying);
      await rig.controller.startUpdate();
      rig.checksum.gate!.complete();
      await first;

      expect(rig.checksum.calls, 1);
      expect(rig.downloader.downloads, 1);
      expect(rig.installer.installed, hasLength(1));
    });

    test('durante a abertura do instalador', () async {
      rig.installer.installGate = Completer<void>();

      final first = rig.controller.startUpdate();
      await pumpEventQueue();
      expect(rig.controller.phase, UpdatePhase.installing);
      await rig.controller.startUpdate();
      await rig.controller.continueAfterPermission();
      rig.installer.installGate!.complete();
      await first;

      expect(rig.downloader.downloads, 1);
      expect(rig.installer.installed, hasLength(1));
    });
  });

  test(
    'erro que não é ArgyError também vira estado de erro, sem travar',
    () async {
      rig.source.manifest = sampleManifest();
      await rig.controller.checkOnStartup();
      rig.downloader.error = const FormatException('resposta torta');

      await rig.controller.startUpdate();

      expect(rig.controller.phase, UpdatePhase.error);
      expect(rig.controller.errorMessage, contains('Falha inesperada'));
      expect(rig.controller.isBusy, isFalse);
    },
  );

  test(
    'erro inesperado na verificação do startup continua silencioso',
    () async {
      rig.source.error = const FormatException('json torto');

      await rig.controller.checkOnStartup();

      expect(rig.controller.phase, UpdatePhase.idle);
      expect(rig.controller.shouldShowBanner, isFalse);
    },
  );
}
