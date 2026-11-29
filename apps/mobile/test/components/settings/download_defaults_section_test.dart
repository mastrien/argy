import 'package:argy/components/settings/app_settings_controller.dart';
import 'package:argy/components/settings/download_defaults_section.dart';
import 'package:argy/domain/media/audio_output_format.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/in_memory_library_ports.dart';
import '../../support/pump_with_argy_theme.dart';

Future<(AppSettingsController, InMemoryAppSettings)> _pump(
  WidgetTester tester,
) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final port = InMemoryAppSettings();
  final controller = AppSettingsController(port);
  addTearDown(controller.dispose);
  await controller.load();
  await pumpWithArgyTheme(
    tester,
    ListenableBuilder(
      listenable: controller,
      builder: (context, _) => DownloadDefaultsSection(controller: controller),
    ),
  );
  return (controller, port);
}

bool _bitrateEnabled(WidgetTester tester, String label) =>
    tester
        .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label))
        .onSelected !=
    null;

void main() {
  testWidgets('escolher formato e bitrate grava nas configurações', (
    tester,
  ) async {
    final (_, port) = await _pump(tester);

    await tester.tap(find.text('OPUS'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('192 kbps'));
    await tester.pumpAndSettle();

    expect(port.stored.defaultAudioFormat, AudioOutputFormat.opus);
    expect(port.stored.defaultBitrateKbps, 192);
  });

  testWidgets('FLAC desabilita o seletor de bitrate', (tester) async {
    await _pump(tester);
    expect(_bitrateEnabled(tester, '320 kbps'), isTrue);

    await tester.tap(find.text('FLAC'));
    await tester.pumpAndSettle();

    for (final bitrate in allowedAudioBitratesKbps) {
      expect(_bitrateEnabled(tester, '$bitrate kbps'), isFalse);
    }
    await tester.tap(find.text('MP3'));
    await tester.pumpAndSettle();
    expect(_bitrateEnabled(tester, '320 kbps'), isTrue);
  });

  testWidgets('pasta de saída é gravada sem espaços e vazia é recusada', (
    tester,
  ) async {
    final (controller, port) = await _pump(tester);

    await tester.enterText(find.byType(TextField), '  /sdcard/Argy  ');
    await tester.tap(find.byTooltip('Salvar pasta de saída'));
    await tester.pumpAndSettle();
    expect(port.stored.outputDirectory, '/sdcard/Argy');

    await tester.enterText(find.byType(TextField), '   ');
    await tester.tap(find.byTooltip('Salvar pasta de saída'));
    await tester.pumpAndSettle();
    expect(controller.errorMessage, 'A pasta de saída não pode estar vazia.');
    expect(port.stored.outputDirectory, '/sdcard/Argy');
  });
}
