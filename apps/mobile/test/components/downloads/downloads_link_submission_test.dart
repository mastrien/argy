import 'dart:async';

import 'package:argy/components/downloads/downloads_section.dart';
import 'package:argy/components/downloads/failed_link_card.dart';
import 'package:argy/components/downloads/probing_link_card.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:argy/services/media_tools_port.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/pump_with_argy_theme.dart';
import '../../support/test_services.dart';
import '../../support/wait_until.dart';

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

void main() {
  Future<void> submit(WidgetTester tester, String url) async {
    await tester.enterText(find.byType(TextField), url);
    await tester.tap(find.byTooltip('Adicionar à fila'));
    // A barra indeterminada nunca assenta: não dá para usar pumpAndSettle.
    await tester.pump();
    await tester.pump();
  }

  String fieldText(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).controller!.text;

  testWidgets('enquanto consulta o link, mostra o andamento na hora', (
    tester,
  ) async {
    final stack = await _pump(tester);
    stack.tools.probeGate = Completer<void>();

    await submit(tester, ' https://youtu.be/lento ');

    expect(find.byType(ProbingLinkCard), findsOneWidget);
    expect(find.text('Consultando o link...'), findsOneWidget);
    expect(find.text('https://youtu.be/lento'), findsOneWidget);
    expect(find.textContaining('Nenhum download ainda'), findsNothing);
    final button = tester.widget<IconButton>(find.byType(IconButton));
    expect(button.onPressed, isNull);

    stack.tools.probeGate!.complete();
    await tester.pumpAndSettle();
    expect(find.byType(ProbingLinkCard), findsNothing);
  });

  testWidgets('Enter durante a consulta não envia o link de novo', (
    tester,
  ) async {
    final stack = await _pump(tester);
    stack.tools.probeGate = Completer<void>();
    await submit(tester, 'https://youtu.be/um');

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(stack.tools.probeStarts, ['https://youtu.be/um']);
    stack.tools.probeGate!.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('a consulta continua visível depois de trocar de aba', (
    tester,
  ) async {
    final stack = await _pump(tester);
    stack.tools.probeGate = Completer<void>();
    await submit(tester, 'https://youtu.be/aba');

    await pumpWithArgyTheme(tester, const SizedBox());
    await pumpWithArgyTheme(tester, DownloadsSection(queue: stack.queue));
    await tester.pump();

    expect(find.byType(ProbingLinkCard), findsOneWidget);
    stack.tools.probeGate!.complete();
    await tester.pumpAndSettle();
    expect(find.byType(ProbingLinkCard), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('falha na consulta mantém o motivo e o link na tela', (
    tester,
  ) async {
    final stack = await _pump(tester);
    stack.tools.probeError = const ArgyToolExecutionError('vídeo indisponível');

    await submit(tester, 'https://youtu.be/ruim');
    await tester.pumpAndSettle();

    expect(find.byType(FailedLinkCard), findsOneWidget);
    expect(find.textContaining('vídeo indisponível'), findsOneWidget);
    expect(find.textContaining('Nenhum download ainda'), findsNothing);
    expect(find.byType(ProbingLinkCard), findsNothing);
    expect(fieldText(tester), 'https://youtu.be/ruim');

    // Uma mudança posterior na fila recarrega a lista sem apagar o aviso.
    await stack.queue.recoverInterruptedJobs();
    await tester.pumpAndSettle();
    expect(find.byType(FailedLinkCard), findsOneWidget);
  });

  testWidgets('falha com a aba trocada durante a consulta continua visível', (
    tester,
  ) async {
    final stack = await _pump(tester);
    stack.tools.probeGate = Completer<void>();
    await submit(tester, 'https://youtu.be/ruim');
    await pumpWithArgyTheme(tester, const SizedBox());
    await pumpWithArgyTheme(tester, DownloadsSection(queue: stack.queue));
    await tester.pump();
    // A consulta em curso bloqueia o envio também na tela recriada.
    expect(
      tester.widget<IconButton>(find.byType(IconButton)).onPressed,
      isNull,
    );

    stack.tools.probeError = const ArgyToolExecutionError('vídeo indisponível');
    stack.tools.probeGate!.complete();
    await tester.pumpAndSettle();

    expect(find.textContaining('https://youtu.be/ruim'), findsOneWidget);
    expect(find.textContaining('vídeo indisponível'), findsOneWidget);
  });

  testWidgets('falha ocorrida com a aba fechada aparece na volta', (
    tester,
  ) async {
    final stack = await _pump(tester);
    stack.tools.probeGate = Completer<void>();
    await submit(tester, 'https://youtu.be/ruim');
    await pumpWithArgyTheme(tester, const SizedBox());

    stack.tools.probeError = const ArgyToolExecutionError('vídeo indisponível');
    stack.tools.probeGate!.complete();
    await tester.pumpAndSettle();
    await pumpWithArgyTheme(tester, DownloadsSection(queue: stack.queue));
    await tester.pumpAndSettle();

    expect(find.textContaining('vídeo indisponível'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tentar novamente reenvia o link e troca o aviso pelo job', (
    tester,
  ) async {
    final stack = await _pump(tester);
    stack.tools.probeError = const ArgyToolExecutionError('sem rede');
    await submit(tester, 'https://youtu.be/v9');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();
    // Falhar de novo não duplica o aviso.
    expect(find.byType(FailedLinkCard), findsOneWidget);

    stack.tools.probeError = null;
    stack.tools.probedEntries = const [
      ProbedMediaEntry(
        url: 'https://www.youtube.com/watch?v=v9',
        title: 'Faixa nove',
        author: 'Canal',
        durationSeconds: 200,
      ),
    ];
    await tester.tap(find.text('Tentar novamente'));
    await tester.runAsync(() async {
      await waitUntil(() => stack.tools.downloadStarts.isNotEmpty);
      await stack.queue.whenIdle();
      await pumpEventQueue();
    });
    await tester.pumpAndSettle();

    expect(find.byType(FailedLinkCard), findsNothing);
    expect(stack.tools.probeStarts, hasLength(3));
    expect(find.text('Concluído'), findsOneWidget);
  });

  testWidgets('dispensar remove o aviso', (tester) async {
    await _pump(tester);
    await submit(tester, 'https://exemplo.com/nada');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Dispensar'));
    await tester.pumpAndSettle();

    expect(find.byType(FailedLinkCard), findsNothing);
    expect(find.textContaining('Nenhum download ainda'), findsOneWidget);
  });

  testWidgets('erro inesperado na consulta não trava o envio', (tester) async {
    final stack = await _pump(tester);
    stack.tools.probeError = StateError('quebrou');

    await submit(tester, 'https://youtu.be/x');
    await tester.pumpAndSettle();

    expect(find.textContaining('Falha inesperada'), findsOneWidget);
    expect(
      tester.widget<IconButton>(find.byType(IconButton)).onPressed,
      isNotNull,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('texto editado durante a consulta não é apagado', (tester) async {
    final stack = await _pump(tester);
    stack.tools.probeGate = Completer<void>();
    await submit(tester, 'https://youtu.be/primeiro');

    await tester.enterText(find.byType(TextField), 'https://youtu.be/segundo');
    stack.tools.probeGate!.complete();
    await tester.pumpAndSettle();

    expect(fieldText(tester), 'https://youtu.be/segundo');
  });
}
