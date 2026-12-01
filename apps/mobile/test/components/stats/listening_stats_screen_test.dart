import 'dart:async';

import 'package:argy/components/stats/listening_bar_chart.dart';
import 'package:argy/components/stats/listening_stats_controller.dart';
import 'package:argy/components/stats/listening_stats_screen.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:argy/domain/stats/listening_record.dart';
import 'package:argy/domain/stats/listening_summary.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/in_memory_listening_stats.dart';
import '../../support/pump_with_argy_theme.dart';

final DateTime _now = DateTime(2026, 12, 1, 15);

ListeningRecord _record(
  String day,
  String id,
  int minutes, {
  MediaSourceProvider provider = MediaSourceProvider.youtube,
  MediaCategory category = MediaCategory.music,
}) => ListeningRecord(
  day: day,
  mediaId: id,
  title: 'Título $id',
  author: 'Autor $id',
  provider: provider,
  category: category,
  listenedMs: minutes * 60000,
);

Future<InMemoryListeningStats> _pump(
  WidgetTester tester, {
  List<ListeningRecord> records = const [],
  InMemoryListeningStats? source,
}) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final stats = source ?? InMemoryListeningStats();
  for (final record in records) {
    await stats.addListening(record);
  }
  await pumpWithArgyTheme(
    tester,
    ListeningStatsScreen(stats: stats, clock: () => _now),
  );
  await tester.pumpAndSettle();
  return stats;
}

void main() {
  testWidgets('mostra total, origem, categoria e as mais ouvidas', (
    tester,
  ) async {
    await _pump(
      tester,
      records: [
        _record('2026-12-01', 'a', 30),
        _record(
          '2026-11-29',
          'b',
          90,
          provider: MediaSourceProvider.googleDrive,
          category: MediaCategory.podcast,
        ),
      ],
    );

    expect(find.text('2 h 00 min'), findsOneWidget);
    expect(find.text('em 2 dias com reprodução'), findsOneWidget);
    expect(find.text('Por origem'), findsOneWidget);
    expect(find.text('YouTube'), findsOneWidget);
    expect(find.text('Google Drive'), findsOneWidget);
    expect(find.text('Podcasts'), findsOneWidget);
    expect(find.text('Título b'), findsOneWidget);
    expect(find.text('1 h 30 min'), findsWidgets);
    expect(find.byType(ListeningBarChart), findsOneWidget);
  });

  testWidgets('os rótulos de 30 dias aparecem inteiros em 320 px', (
    tester,
  ) async {
    await _pump(tester, records: [_record('2026-12-01', 'a', 10)]);
    tester.view.physicalSize = const Size(320, 640);
    await tester.pumpAndSettle();

    await tester.tap(find.text('30 dias'));
    await tester.pumpAndSettle();

    // Hoje é 1; o rótulo de dois dígitos mais próximo é o 26.
    for (final label in ['1', '26', '11']) {
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.byType(ListeningBarChart),
          matching: find.text(label),
        ),
      );
      // A barra tem ~9,6 px; o texto de dois dígitos precisa ser maior que ela.
      expect(paragraph.didExceedMaxLines, isFalse, reason: label);
      if (label.length > 1) {
        expect(paragraph.size.width, greaterThan(12), reason: label);
      }
    }
  });

  for (final scale in const [1.0, 1.3, 2.0]) {
    testWidgets('rótulos de meses não se sobrepõem em 320 px, fonte $scale', (
      tester,
    ) async {
      await _pump(tester, records: [_record('2026-12-01', 'a', 10)]);
      tester.view.physicalSize = const Size(320, 640);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();

      // Com fonte grande as abas rolam na horizontal.
      await tester.ensureVisible(find.text('Tudo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tudo'));
      await tester.pumpAndSettle();

      final chart = find.byType(ListeningBarChart);
      final rects = <Rect>[
        for (final label in const [
          'jan',
          'fev',
          'mar',
          'abr',
          'mai',
          'jun',
          'jul',
          'ago',
          'set',
          'out',
          'nov',
          'dez',
        ])
          for (final element
              in find
                  .descendant(of: chart, matching: find.text(label))
                  .evaluate())
            tester.getRect(find.byWidget(element.widget)),
      ]..sort((a, b) => a.left.compareTo(b.left));
      expect(rects, isNotEmpty);
      for (var i = 1; i < rects.length; i++) {
        expect(
          rects[i].left - rects[i - 1].right,
          greaterThanOrEqualTo(0),
          reason: 'rótulos $i e ${i - 1} em fonte $scale',
        );
      }
      // O mês atual sempre aparece.
      expect(
        find.descendant(of: chart, matching: find.text('dez')),
        findsOneWidget,
      );
    });
  }

  testWidgets('a altura do gráfico acompanha a fonte ampliada', (tester) async {
    await _pump(tester, records: [_record('2026-12-01', 'a', 10)]);
    final normal = tester.getSize(find.byType(ListeningBarChart)).height;

    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();

    final enlarged = tester.getSize(find.byType(ListeningBarChart)).height;
    expect(enlarged - normal, closeTo(18, 0.5));
  });

  testWidgets('trocar de período mostra o carregamento sobre o resumo', (
    tester,
  ) async {
    final slow = _GatedStats();
    await slow.addListening(_record('2026-12-01', 'a', 10));
    await pumpWithArgyTheme(
      tester,
      ListeningStatsScreen(stats: slow, clock: () => _now),
    );
    await tester.pumpAndSettle();
    final loading = find.byKey(const ValueKey('stats-loading'));
    expect(loading, findsNothing);

    slow.gate = Completer<void>();
    await tester.tap(find.text('30 dias'));
    await tester.pump();

    expect(loading, findsOneWidget);
    expect(find.text('10 min'), findsWidgets);
    slow.gate!.complete();
    await tester.pumpAndSettle();
    expect(loading, findsNothing);
  });

  testWidgets('na primeira carga só o indicador central aparece', (
    tester,
  ) async {
    final slow = _GatedStats()..gate = Completer<void>();
    await pumpWithArgyTheme(
      tester,
      ListeningStatsScreen(stats: slow, clock: () => _now),
    );
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byKey(const ValueKey('stats-loading')), findsNothing);
    slow.gate!.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('sem nada ouvido explica em vez de mostrar gráficos vazios', (
    tester,
  ) async {
    await _pump(tester);

    expect(find.text('Nada ouvido neste período ainda.'), findsOneWidget);
    expect(find.byType(ListeningBarChart), findsNothing);
  });

  testWidgets('trocar o período refaz o resumo', (tester) async {
    await _pump(
      tester,
      records: [
        _record('2026-12-01', 'a', 10),
        _record('2026-11-10', 'b', 20),
        _record('2026-05-01', 'c', 40),
      ],
    );
    expect(find.text('10 min'), findsWidgets);
    expect(find.text('Título b'), findsNothing);

    await tester.tap(find.text('30 dias'));
    await tester.pumpAndSettle();
    expect(find.text('30 min'), findsWidgets);
    expect(find.text('Título b'), findsOneWidget);
    expect(find.text('Título c'), findsNothing);

    await tester.tap(find.text('Tudo'));
    await tester.pumpAndSettle();
    expect(find.text('1 h 10 min'), findsWidgets);
    expect(find.text('Título c'), findsOneWidget);
  });

  testWidgets('falha de leitura aparece na tela', (tester) async {
    await _pump(tester, source: InMemoryListeningStats()..failsOnRead = true);

    expect(find.text('leitura falhou'), findsOneWidget);
  });

  testWidgets('apagar o histórico pede confirmação', (tester) async {
    final stats = await _pump(
      tester,
      records: [_record('2026-12-01', 'a', 10)],
    );

    await tester.tap(find.byTooltip('Apagar histórico'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(stats.all, hasLength(1));

    await tester.tap(find.byTooltip('Apagar histórico'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apagar'));
    await tester.pumpAndSettle();

    expect(stats.all, isEmpty);
    expect(find.text('Nada ouvido neste período ainda.'), findsOneWidget);
  });

  testWidgets('as barras têm descrição para leitores de tela', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, records: [_record('2026-12-01', 'a', 12)]);

    expect(find.bySemanticsLabel(RegExp(r'T: 12 min')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'S: 0 min')), findsWidgets);
    semantics.dispose();
  });

  for (final (width, height, scale) in const [
    (320.0, 568.0, 1.0),
    (320.0, 640.0, 2.0),
    (800.0, 360.0, 1.0),
  ]) {
    testWidgets('cabe em ${width}x$height com fonte $scale', (tester) async {
      await _pump(
        tester,
        records: [
          for (var i = 0; i < 6; i++)
            _record(
              '2026-12-01',
              'faixa-$i',
              10 + i,
              category: i.isEven ? MediaCategory.music : MediaCategory.podcast,
            ),
        ],
      );
      tester.view.physicalSize = Size(width, height);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Mais ouvidas'),
        100,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('Mais ouvidas'), findsOneWidget);
    });
  }

  group('controlador', () {
    test('resposta antiga não sobrescreve a do período escolhido', () async {
      final slow = _SlowStats();
      final controller = ListeningStatsController(slow, clock: () => _now);
      addTearDown(controller.dispose);

      final first = controller.load();
      await pumpEventQueue();
      final second = controller.selectRange(StatsRange.month);
      await pumpEventQueue();
      slow.completers[1].complete([_record('2026-12-01', 'novo', 20)]);
      await second;
      slow.completers[0].complete([_record('2026-12-01', 'velho', 99)]);
      await first;

      expect(controller.summary!.totalMs ~/ 60000, 20);
      expect(controller.range, StatsRange.month);
      expect(controller.isLoading, isFalse);
    });

    test('falha ao apagar mostra o erro e mantém o resumo', () async {
      final stats = _FailingClear();
      await stats.addListening(_record('2026-12-01', 'a', 5));
      final controller = ListeningStatsController(stats, clock: () => _now);
      addTearDown(controller.dispose);
      await controller.load();

      await controller.clearHistory();

      expect(controller.errorMessage, 'sem permissão');
      expect(controller.summary!.totalMs ~/ 60000, 5);
    });
  });
}

class _GatedStats extends InMemoryListeningStats {
  Completer<void>? gate;

  @override
  Future<List<ListeningRecord>> listFrom(String? firstDay) async {
    await gate?.future;
    return super.listFrom(firstDay);
  }
}

class _SlowStats extends InMemoryListeningStats {
  final List<Completer<List<ListeningRecord>>> completers = [];

  @override
  Future<List<ListeningRecord>> listFrom(String? firstDay) {
    final completer = Completer<List<ListeningRecord>>();
    completers.add(completer);
    return completer.future;
  }
}

class _FailingClear extends InMemoryListeningStats {
  @override
  Future<void> clear() async =>
      throw const ArgyPersistenceError('sem permissão');
}
