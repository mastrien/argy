import 'dart:async';

import 'package:argy/components/theme/appearance_controller.dart';
import 'package:argy/domain/appearance/argy_accent_color.dart';
import 'package:argy/domain/appearance/appearance_preferences.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/in_memory_appearance_adapter.dart';

void main() {
  late InMemoryAppearanceAdapter adapter;
  late AppearanceController controller;

  setUp(() {
    adapter = InMemoryAppearanceAdapter();
    controller = AppearanceController(adapter);
  });

  test('restaura o que estava gravado', () async {
    adapter.stored = const AppearancePreferences(
      accentColor: ArgyAccentColor.red,
    );

    await controller.restore();

    expect(controller.preferences.accentColor, ArgyAccentColor.red);
  });

  test('falha de leitura mantém os padrões e expõe o motivo', () async {
    adapter.failsOnLoad = true;

    await controller.restore();

    expect(controller.preferences, const AppearancePreferences());
    expect(controller.errorMessage, 'leitura indisponível');
  });

  test('a tela muda antes de a escrita terminar', () async {
    adapter.saveGates.add(Completer<void>());
    var notifications = 0;
    controller.addListener(() => notifications++);

    final saving = controller.selectAccentColor(ArgyAccentColor.blue);

    expect(controller.preferences.accentColor, ArgyAccentColor.blue);
    expect(notifications, 1);
    adapter.saveGates.single.complete();
    await saving;
    expect(adapter.stored.accentColor, ArgyAccentColor.blue);
  });

  test('escrita lenta não sobrescreve a escolha mais recente', () async {
    adapter.saveGates.add(Completer<void>());

    final first = controller.selectAccentColor(ArgyAccentColor.green);
    final second = controller.selectThemeMode(ArgyThemeMode.light);
    await pumpEventQueue();

    expect(adapter.startedSaves, hasLength(1));
    adapter.saveGates.single.complete();
    await Future.wait([first, second]);
    expect(
      adapter.stored,
      const AppearancePreferences(
        themeMode: ArgyThemeMode.light,
        accentColor: ArgyAccentColor.green,
      ),
    );
  });

  test('erro de escrita aparece e some na próxima gravação', () async {
    adapter.failsOnSave = true;
    await controller.selectAccentColor(ArgyAccentColor.orange);
    expect(controller.errorMessage, 'disco cheio');

    adapter.failsOnSave = false;
    await controller.selectAccentColor(ArgyAccentColor.yellow);

    expect(controller.errorMessage, isNull);
    expect(adapter.stored.accentColor, ArgyAccentColor.yellow);
  });

  test('repetir a escolha atual não grava de novo', () async {
    await controller.selectAccentColor(ArgyAccentColor.pink);

    expect(adapter.startedSaves, isEmpty);
  });
}
