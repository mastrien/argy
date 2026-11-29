import 'dart:async';

import 'package:argy/components/argy_mobile_app.dart';
import 'package:argy/components/theme/appearance_controller.dart';
import 'package:argy/components/update/update_check_tile.dart';
import 'package:argy/components/update/update_notification_banner.dart';
import 'package:argy/domain/mobile_runtime_health.dart';
import 'package:argy/services/update_ports.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_update_ports.dart';
import '../../support/in_memory_appearance_adapter.dart';
import '../../support/pump_with_argy_theme.dart';
import '../../support/test_services.dart';

Future<void> _pumpBanner(WidgetTester tester, UpdateRig rig) async {
  await pumpWithArgyTheme(
    tester,
    UpdateNotificationBanner(controller: rig.controller),
  );
}

Future<TestServices> _pumpApp(
  WidgetTester tester, {
  void Function(UpdateRig update)? arrange,
}) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final stack = TestServices();
  addTearDown(stack.queue.dispose);
  arrange?.call(stack.update);
  await tester.pumpWidget(
    ArgyMobileApp(
      health: evaluateMobileRuntimeHealth('0.1.0'),
      appearance: AppearanceController(InMemoryAppearanceAdapter()),
      services: stack.services,
    ),
  );
  await tester.pumpAndSettle();
  return stack;
}

void main() {
  testWidgets('atualizado: o banner fica oculto', (tester) async {
    final rig = UpdateRig();
    rig.source.manifest = sampleManifest(version: '0.1.0');
    await rig.controller.checkOnStartup();

    await _pumpBanner(tester, rig);

    expect(
      find.descendant(
        of: find.byType(UpdateNotificationBanner),
        matching: find.byType(Material),
      ),
      findsNothing,
    );
    expect(find.text('Atualizar'), findsNothing);
  });

  testWidgets('no startup com versão nova: aviso com [Atualizar] ao lado', (
    tester,
  ) async {
    final stack = await _pumpApp(
      tester,
      arrange: (update) =>
          update.source.manifest = sampleManifest(version: '0.2.0'),
    );

    final message = find.text('Nova versão 0.2.0 disponível.');
    final button = find.text('Atualizar');
    expect(message, findsOneWidget);
    expect(button, findsOneWidget);
    final messageRect = tester.getRect(message);
    final buttonRect = tester.getRect(button);
    expect(buttonRect.left, greaterThan(messageRect.left));
    expect((buttonRect.center.dy - messageRect.center.dy).abs(), lessThan(20));

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(stack.update.installer.installed, ['/cache/argy-update.apk']);
  });

  testWidgets('sem versão nova ou sem rede no startup: nenhum aviso', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      arrange: (update) => update.source.error = updateFailure('sem rede'),
    );

    expect(find.text('Atualizar'), findsNothing);
    expect(find.text('sem rede'), findsNothing);
  });

  testWidgets('baixando: mostra o percentual e esconde [Atualizar]', (
    tester,
  ) async {
    final rig = UpdateRig();
    rig.source.manifest = sampleManifest();
    rig.downloader
      ..progress = const [(40, 100)]
      ..gate = Completer<void>();
    await rig.controller.checkOnStartup();
    await _pumpBanner(tester, rig);

    final updating = rig.controller.startUpdate();
    await tester.pump();
    await tester.pump();

    expect(find.text('40%'), findsOneWidget);
    expect(find.text('Baixando a versão 0.2.0'), findsOneWidget);
    expect(find.text('Atualizar'), findsNothing);
    rig.downloader.gate!.complete();
    await updating;
    await tester.pumpAndSettle();
  });

  testWidgets('erro de checksum mostra o motivo e permite tentar de novo', (
    tester,
  ) async {
    final rig = UpdateRig();
    rig.source.manifest = sampleManifest();
    rig.checksum.digest = 'f' * 64;
    await rig.controller.checkOnStartup();
    await _pumpBanner(tester, rig);

    await rig.controller.startUpdate();
    await tester.pumpAndSettle();

    expect(find.textContaining('checksum'), findsOneWidget);
    rig.checksum.digest = goodSha256;
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();
    expect(rig.installer.installed, hasLength(1));
  });

  testWidgets('sem permissão: orienta, abre as configurações e continua', (
    tester,
  ) async {
    final rig = UpdateRig();
    rig.source.manifest = sampleManifest();
    rig.installer.permission = ApkInstallPermission.needsUserAuthorization;
    await rig.controller.checkOnStartup();
    await _pumpBanner(tester, rig);
    await rig.controller.startUpdate();
    await tester.pumpAndSettle();

    expect(find.textContaining('Autorize o Argy a instalar'), findsOneWidget);
    await tester.tap(find.text('Abrir configurações'));
    expect(rig.installer.settingsOpened, 1);
    rig.installer.permission = ApkInstallPermission.granted;
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();

    expect(rig.installer.installed, hasLength(1));
  });

  testWidgets('dispensar esconde o aviso', (tester) async {
    final rig = UpdateRig();
    rig.source.manifest = sampleManifest();
    await rig.controller.checkOnStartup();
    await _pumpBanner(tester, rig);

    await tester.tap(find.byTooltip('Dispensar aviso de atualização'));
    await tester.pumpAndSettle();

    expect(find.text('Atualizar'), findsNothing);
  });

  testWidgets('Configurações: botão manual informa que está atualizado', (
    tester,
  ) async {
    final rig = UpdateRig();
    rig.source.manifest = sampleManifest(version: '0.1.0');
    await pumpWithArgyTheme(
      tester,
      UpdateCheckTile(controller: rig.controller, currentVersion: '0.1.0'),
    );
    expect(find.text('Versão instalada: 0.1.0'), findsOneWidget);

    await tester.tap(find.text('Verificar atualizações'));
    await tester.pumpAndSettle();

    expect(
      find.text('Você já está na versão mais recente (0.1.0).'),
      findsOneWidget,
    );
  });

  testWidgets('Configurações: erro de rede aparece e dá para repetir', (
    tester,
  ) async {
    final rig = UpdateRig();
    rig.source.error = updateFailure('sem rede');
    await pumpWithArgyTheme(
      tester,
      UpdateCheckTile(controller: rig.controller, currentVersion: '0.1.0'),
    );

    await tester.tap(find.text('Verificar atualizações'));
    await tester.pumpAndSettle();
    expect(find.text('sem rede'), findsOneWidget);

    rig.source
      ..error = null
      ..manifest = sampleManifest(version: '0.3.0');
    await tester.tap(find.text('Verificar atualizações'));
    await tester.pumpAndSettle();
    expect(find.text('Versão 0.3.0 disponível.'), findsOneWidget);
  });

  testWidgets('o botão manual existe na aba Ajustes do app', (tester) async {
    await _pumpApp(tester);

    await tester.tap(find.text('Ajustes'));
    await tester.pumpAndSettle();

    expect(find.text('Verificar atualizações'), findsOneWidget);
  });
}
