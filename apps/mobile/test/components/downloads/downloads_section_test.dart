import 'dart:async';

import 'package:argy/components/downloads/downloads_section.dart';
import 'package:argy/components/downloads/probing_link_card.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/downloads/download_job.dart';
import 'package:argy/domain/downloads/download_job_stage.dart';
import 'package:argy/domain/media/audio_output_format.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:argy/services/media_tools_port.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/pump_with_argy_theme.dart';
import '../../support/test_services.dart';
import '../../support/wait_until.dart';

DownloadJob _job(
  String id,
  DownloadJobStage stage, {
  int progress = 0,
  String message = 'Na fila aguardando processamento.',
  String? cancellation,
  String? tempPath,
  int? tempBytes,
  bool tempDeleted = false,
}) => DownloadJob(
  id: id,
  sourceUrl: 'https://youtu.be/$id',
  sourceProvider: MediaSourceProvider.youtube,
  title: 'Título $id',
  author: 'Canal',
  audioFormat: AudioOutputFormat.mp3,
  bitrateKbps: 320,
  stage: stage,
  progressPercent: progress,
  tempVideoPath: tempPath,
  tempVideoBytes: tempBytes,
  tempVideoDeleted: tempDeleted,
  statusMessage: message,
  cancellationReason: cancellation,
  createdAtEpochMs: 1,
  updatedAtEpochMs: 1,
);

Future<TestServices> _pump(
  WidgetTester tester, [
  List<DownloadJob> jobs = const [],
]) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final stack = TestServices();
  for (final job in jobs) {
    await stack.jobs.insertJob(job);
  }
  addTearDown(stack.queue.dispose);
  await pumpWithArgyTheme(tester, DownloadsSection(queue: stack.queue));
  await tester.pumpAndSettle();
  return stack;
}

void main() {
  testWidgets('vazio: orienta a colar um link', (tester) async {
    await _pump(tester);

    expect(find.textContaining('Nenhum download ainda'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets(
    'em progresso: etapa, percentual, temporário no disco e cancelar',
    (tester) async {
      await _pump(tester, [
        _job(
          'a',
          DownloadJobStage.downloadingTempVideo,
          progress: 40,
          message: 'Baixando vídeo temporário do YouTube...',
          tempPath: '/cache/argy/a/temp.mp4',
          tempBytes: 5 * 1024 * 1024,
        ),
      ]);

      expect(find.text('Título a'), findsOneWidget);
      expect(find.text('Baixando temporário'), findsWidgets);
      expect(find.text('40%'), findsOneWidget);
      expect(
        find.text('Vídeo temporário: /cache/argy/a/temp.mp4'),
        findsOneWidget,
      );
      expect(find.text('Tamanho: 5.0 MB'), findsOneWidget);
      expect(find.text('Vídeo temporário ainda no disco.'), findsOneWidget);
      expect(find.text('Cancelar'), findsOneWidget);
    },
  );

  testWidgets('cancelado: mostra o motivo e não oferece cancelar', (
    tester,
  ) async {
    await _pump(tester, [
      _job(
        'c',
        DownloadJobStage.cancelled,
        message: 'x',
        cancellation:
            'Download cancelado: o link do Google Drive não é um vídeo.',
      ),
    ]);

    expect(find.text('Cancelado'), findsOneWidget);
    expect(
      find.text('Download cancelado: o link do Google Drive não é um vídeo.'),
      findsOneWidget,
    );
    expect(find.text('Cancelar'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('erro com limpeza confirmada', (tester) async {
    await _pump(tester, [
      _job(
        'f',
        DownloadJobStage.failed,
        message: 'ffmpeg falhou',
        tempPath: '/cache/argy/f/temp.mp4',
        tempBytes: 2048,
        tempDeleted: true,
      ),
    ]);

    expect(find.text('Falhou'), findsOneWidget);
    expect(find.text('ffmpeg falhou'), findsOneWidget);
    expect(find.text('Vídeo temporário apagado do disco.'), findsOneWidget);
    expect(find.text('Vídeo temporário ainda no disco.'), findsNothing);
  });

  testWidgets('concluído: histórico expande com a linha do tempo', (
    tester,
  ) async {
    final stack = await _pump(tester, [
      _job(
        'd',
        DownloadJobStage.completed,
        progress: 100,
        message: 'Concluído',
      ),
    ]);
    await stack.jobs.appendEvent(
      'd',
      DownloadJobStage.queued,
      'Tarefa adicionada à fila.',
      1000,
    );
    await stack.jobs.appendEvent(
      'd',
      DownloadJobStage.cleaningTempVideo,
      'Vídeo temporário apagado do disco com confirmação.',
      2000,
    );
    await stack.jobs.appendEvent(
      'd',
      DownloadJobStage.completed,
      'Áudio indexado na biblioteca SQLite.',
      3000,
    );
    expect(find.text('Ocultar histórico'), findsNothing);

    await tester.tap(find.text('Ver histórico'));
    await tester.pumpAndSettle();

    expect(find.text('Ocultar histórico'), findsOneWidget);
    expect(
      find.textContaining('Na fila: Tarefa adicionada à fila.'),
      findsOneWidget,
    );
    expect(
      find.textContaining(
        'Apagando vídeo temporário: Vídeo temporário apagado',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Concluído: Áudio indexado'), findsOneWidget);

    await tester.tap(find.text('Ocultar histórico'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Tarefa adicionada à fila.'), findsNothing);
  });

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

  testWidgets('falha na consulta mantém o erro e o link para tentar de novo', (
    tester,
  ) async {
    final stack = await _pump(tester);
    stack.tools.probeError = const ArgyToolExecutionError('vídeo indisponível');

    await submit(tester, 'https://youtu.be/ruim');
    await tester.pumpAndSettle();

    expect(find.text('vídeo indisponível'), findsOneWidget);
    expect(find.byType(ProbingLinkCard), findsNothing);
    expect(fieldText(tester), 'https://youtu.be/ruim');

    // Uma mudança posterior na fila recarrega a lista sem apagar o erro.
    await stack.queue.recoverInterruptedJobs();
    await tester.pumpAndSettle();
    expect(find.text('vídeo indisponível'), findsOneWidget);

    stack.tools.probeError = null;
    await submit(tester, 'https://youtu.be/ruim');
    await tester.pumpAndSettle();
    expect(find.text('vídeo indisponível'), findsNothing);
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

  testWidgets('colar link do YouTube enfileira, executa e mostra o histórico', (
    tester,
  ) async {
    final stack = await _pump(tester);
    stack.tools.probedEntries = const [
      ProbedMediaEntry(
        url: 'https://www.youtube.com/watch?v=v1',
        title: 'Faixa nova',
        author: 'Canal',
        durationSeconds: 200,
      ),
    ];

    await tester.enterText(find.byType(TextField), 'https://youtu.be/v1');
    await tester.tap(find.byTooltip('Adicionar à fila'));
    await tester.runAsync(() async {
      await waitUntil(() => stack.tools.downloadStarts.isNotEmpty);
      await stack.queue.whenIdle();
      await pumpEventQueue();
    });
    await tester.pumpAndSettle();

    expect(find.text('Título do vídeo'), findsOneWidget);
    expect(find.text('Concluído'), findsOneWidget);
    expect(find.text('Vídeo temporário apagado do disco.'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
  });

  testWidgets('link inválido mostra o erro e mantém o texto digitado', (
    tester,
  ) async {
    await _pump(tester);

    await tester.enterText(find.byType(TextField), 'https://vimeo.com/1');
    await tester.tap(find.byTooltip('Adicionar à fila'));
    await tester.pumpAndSettle();

    expect(find.text('Não foi possível concluir'), findsOneWidget);
    expect(find.textContaining('Origem não suportada'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'https://vimeo.com/1',
    );
  });

  testWidgets('cancelar um job em andamento pelo cartão', (tester) async {
    final stack = await _pump(tester);
    final gate = Completer<void>();
    stack.tools
      ..downloadGate = gate
      ..probedEntries = const [
        ProbedMediaEntry(
          url: 'https://www.youtube.com/watch?v=v1',
          title: 'Faixa lenta',
          author: 'Canal',
          durationSeconds: 200,
        ),
      ];
    await tester.enterText(find.byType(TextField), 'https://youtu.be/v1');
    await tester.tap(find.byTooltip('Adicionar à fila'));
    await tester.runAsync(
      () => waitUntil(() => stack.tools.downloadStarts.isNotEmpty),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cancelar'), findsOneWidget);

    await tester.tap(find.text('Cancelar'));
    gate.complete();
    await tester.runAsync(stack.queue.whenIdle);
    await tester.pumpAndSettle();

    expect(find.text('Cancelado'), findsOneWidget);
    expect(find.text('Cancelado pelo usuário.'), findsOneWidget);
    expect(find.text('Cancelar'), findsNothing);
  });
}
