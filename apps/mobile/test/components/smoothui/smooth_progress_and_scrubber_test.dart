import 'package:argy/components/smoothui/smooth_animated_stepper.dart';
import 'package:argy/components/smoothui/smooth_animated_tabs.dart';
import 'package:argy/components/smoothui/smooth_progress_bar.dart';
import 'package:argy/components/smoothui/smooth_scrubber.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/pump_with_argy_theme.dart';

LinearProgressIndicator _indicator(WidgetTester tester) => tester
    .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));

void main() {
  testWidgets('progresso cobre vazio, parcial e concluído', (tester) async {
    for (final (value, label) in [
      (0.0, '0%'),
      (42.4, '42%'),
      (180.0, '100%'),
    ]) {
      await pumpWithArgyTheme(
        tester,
        SmoothProgressBar(value: value, showPercentage: true),
      );

      expect(find.text(label), findsOneWidget);
    }
    expect(_indicator(tester).value, 1);
  });

  testWidgets('progresso indeterminado esconde a porcentagem', (tester) async {
    await pumpWithArgyTheme(
      tester,
      const SmoothProgressBar(isIndeterminate: true, showPercentage: true),
    );

    expect(_indicator(tester).value, isNull);
    expect(find.textContaining('%'), findsNothing);
  });

  testWidgets('progresso de erro usa o tom destrutivo no tema claro', (
    tester,
  ) async {
    await pumpWithArgyTheme(
      tester,
      const SmoothProgressBar(value: 30, tone: SmoothProgressTone.destructive),
      brightness: Brightness.light,
    );

    expect(_indicator(tester).color, paletteFor(Brightness.light).destructive);
  });

  testWidgets('scrubber só emite o seek ao soltar', (tester) async {
    final seeks = <double>[];
    await pumpWithArgyTheme(
      tester,
      SmoothScrubber(
        currentSeconds: 0,
        durationSeconds: 200,
        onSeek: seeks.add,
      ),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(Slider)),
    );
    await gesture.moveBy(const Offset(40, 0));
    await tester.pump();
    expect(seeks, isEmpty);

    await gesture.up();
    await tester.pump();

    expect(seeks, hasLength(1));
    expect(seeks.single, greaterThan(100));
    expect(seeks.single, lessThanOrEqualTo(200));
  });

  testWidgets('scrubber sem duração fica desabilitado', (tester) async {
    await pumpWithArgyTheme(
      tester,
      SmoothScrubber(currentSeconds: 9, durationSeconds: 0, onSeek: (_) {}),
    );

    expect(tester.widget<Slider>(find.byType(Slider)).onChanged, isNull);
    expect(find.text('00:00'), findsNWidgets(2));
  });

  testWidgets('abas selecionam a habilitada e ignoram a desabilitada', (
    tester,
  ) async {
    final selected = <String>[];
    await pumpWithArgyTheme(
      tester,
      SmoothAnimatedTabs<String>(
        activeId: 'a',
        onChanged: selected.add,
        items: const [
          SmoothTabItem(id: 'a', label: 'Todos', badgeCount: 3),
          SmoothTabItem(id: 'b', label: 'Ativos'),
          SmoothTabItem(id: 'c', label: 'Falhas', isEnabled: false),
        ],
      ),
    );

    await tester.tap(find.text('Ativos'));
    await tester.tap(find.text('Falhas'));

    expect(selected, ['b']);
    expect(find.text('3'), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    testWidgets('stepper anuncia os 5 estados no tema ${brightness.name}', (
      tester,
    ) async {
      await pumpWithArgyTheme(
        tester,
        SmoothAnimatedStepper(
          steps: [
            for (final status in SmoothStepStatus.values)
              SmoothStep(label: status.name, status: status, detail: 'd'),
          ],
        ),
        brightness: brightness,
      );

      for (final announcement in [
        'Pendente',
        'Concluído',
        'Cancelado',
        'Erro',
      ]) {
        expect(find.bySemanticsLabel(RegExp(announcement)), findsOneWidget);
      }
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });
  }
}
