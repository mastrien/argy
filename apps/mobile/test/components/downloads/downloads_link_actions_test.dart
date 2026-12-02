import 'dart:async';

import 'package:argy/components/downloads/downloads_section.dart';
import 'package:argy/components/smoothui/smooth_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/pump_with_argy_theme.dart';
import '../../support/test_services.dart';

Future<TestServices> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final stack = TestServices();
  addTearDown(stack.queue.dispose);
  await pumpWithArgyTheme(tester, DownloadsSection(queue: stack.queue));
  await tester.pumpAndSettle();
  return stack;
}

void _mockClipboard({String? text, Object? error}) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.getData') {
          if (error != null) throw error;
          if (text == null) return null;
          return <String, Object?>{'text': text};
        }
        return null;
      });
  addTearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null),
  );
}

SmoothButton _buttonLabeled(WidgetTester tester, String label) => tester.widget(
  find.ancestor(of: find.text(label), matching: find.byType(SmoothButton)),
);

TextEditingController _urlController(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField)).controller!;

void main() {
  testWidgets('limpar começa desabilitado, habilita com texto e limpa', (
    tester,
  ) async {
    await _pump(tester);

    expect(_buttonLabeled(tester, 'Limpar').onPressed, isNull);
    expect(_buttonLabeled(tester, 'Colar').onPressed, isNotNull);

    await tester.enterText(find.byType(TextField), 'https://youtu.be/abc');
    await tester.pump();
    expect(_buttonLabeled(tester, 'Limpar').onPressed, isNotNull);

    await tester.tap(find.text('Limpar'));
    await tester.pump();

    expect(_urlController(tester).text, isEmpty);
    expect(_buttonLabeled(tester, 'Limpar').onPressed, isNull);
  });

  testWidgets('colar preenche com texto trimado e posiciona cursor no fim', (
    tester,
  ) async {
    _mockClipboard(text: '  https://youtu.be/colado \n');
    await _pump(tester);

    await tester.tap(find.text('Colar'));
    await tester.pump();

    final controller = _urlController(tester);
    expect(controller.text, 'https://youtu.be/colado');
    expect(
      controller.selection,
      const TextSelection.collapsed(offset: 'https://youtu.be/colado'.length),
    );
    expect(_buttonLabeled(tester, 'Limpar').onPressed, isNotNull);
  });

  testWidgets('colar com clipboard vazio ou espaços preserva o campo atual', (
    tester,
  ) async {
    _mockClipboard(text: '   \n\t ');
    await _pump(tester);
    await tester.enterText(find.byType(TextField), 'https://youtu.be/atual');
    await tester.pump();

    await tester.tap(find.text('Colar'));
    await tester.pump();
    expect(_urlController(tester).text, 'https://youtu.be/atual');

    _mockClipboard(text: null);
    await tester.tap(find.text('Colar'));
    await tester.pump();
    expect(_urlController(tester).text, 'https://youtu.be/atual');
  });

  testWidgets('colar trata PlatformException sem lançar exceção', (
    tester,
  ) async {
    _mockClipboard(error: PlatformException(code: 'unavailable'));
    await _pump(tester);
    await tester.enterText(find.byType(TextField), 'https://youtu.be/ok');
    await tester.pump();

    await tester.tap(find.text('Colar'));
    await tester.pump();

    expect(_urlController(tester).text, 'https://youtu.be/ok');
    expect(tester.takeException(), isNull);
  });

  testWidgets('colar e limpar ficam desabilitados enquanto enfileira link', (
    tester,
  ) async {
    final stack = await _pump(tester);
    stack.tools.probeGate = Completer<void>();

    await tester.enterText(find.byType(TextField), 'https://youtu.be/lento');
    await tester.tap(find.byTooltip('Adicionar à fila'));
    await tester.pump();
    await tester.pump();

    expect(_buttonLabeled(tester, 'Colar').onPressed, isNull);
    expect(_buttonLabeled(tester, 'Limpar').onPressed, isNull);

    stack.tools.probeGate!.complete();
    await tester.pumpAndSettle();

    expect(_buttonLabeled(tester, 'Colar').onPressed, isNotNull);
  });
}
