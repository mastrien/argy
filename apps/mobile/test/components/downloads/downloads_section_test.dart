import 'dart:async';

import 'package:argy/components/downloads/downloads_section.dart';
import 'package:argy/domain/downloads/download_job.dart';
import 'package:argy/domain/downloads/download_job_stage.dart';
import 'package:argy/domain/media/audio_output_format.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:argy/services/media_tools_port.dart';
import 'package:argy/services/retained_downloads.dart';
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
  testWidgets('falha com vídeo mantido oferece repetir ou apagar', (
    tester,
  ) async {
    final stack = await _pump(tester, [
      _job('k', DownloadJobStage.failed, tempPath: '/staging/k/temp.mp4'),
    ]);
    stack.workspace.simulateToolOutput('k', 'temp.mp4', [1]);

    expect(find.text('Tentar novamente'), findsOneWidget);
    await tester.tap(find.text('Apagar vídeo'));
    await tester.pumpAndSettle();

    expect(find.text('Apagar vídeo'), findsNothing);
    expect(find.text('Tentar novamente'), findsNothing);
    expect(find.text('Vídeo temporário apagado do disco.'), findsOneWidget);
    expect(await stack.workspace.stagingDirectoryExists('k'), isFalse);
  });

  testWidgets('tentar novamente sem o vídeo no disco explica no card', (
    tester,
  ) async {
    await _pump(tester, [
      _job('g', DownloadJobStage.failed, tempPath: '/staging/g/temp.mp4'),
    ]);

    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();

    expect(find.text(missingRetainedVideoMessage), findsOneWidget);
    expect(find.text('Tentar novamente'), findsNothing);
  });

  testWidgets('sem vídeo mantido, não há botões de retomada', (tester) async {
    await _pump(tester, [
      _job('a', DownloadJobStage.failed),
      _job('b', DownloadJobStage.failed, tempPath: '/t', tempDeleted: true),
      _job('c', DownloadJobStage.completed, tempPath: '/t'),
      _job('d', DownloadJobStage.convertingAudio, tempPath: '/t'),
    ]);

    expect(find.text('Tentar novamente'), findsNothing);
    expect(find.text('Apagar vídeo'), findsNothing);
  });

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

    expect(find.text('Não foi possível adicionar o link'), findsOneWidget);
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
