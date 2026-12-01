import 'package:argy/components/library/playlist_track_picker_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/in_memory_library_ports.dart';
import '../../support/playlist_picker_rig.dart';

/// (largura, altura, teclado, escala da fonte), em dp.
const List<(double, double, double, double)> _screens = [
  (800, 360, 200, 1),
  (800, 360, 0, 1),
  (640, 360, 0, 1.3),
  (320, 640, 280, 1),
  (320, 640, 280, 1.3),
  (360, 640, 300, 1.5),
  (320, 568, 260, 1),
  (320, 640, 280, 2),
  (360, 800, 300, 1),
];

InMemoryMediaLibrary _longTitles() => InMemoryMediaLibrary([
  for (final id in ['a', 'b', 'c'])
    sampleMediaItem(
      id,
      title: 'Um título muito longo que não cabe numa linha estreita $id',
      author: 'Um autor também bastante comprido',
    ),
]);

void _resize(WidgetTester tester, (double, double, double, double) screen) {
  final (width, height, keyboard, textScale) = screen;
  tester.view.physicalSize = Size(width, height);
  tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.resetViewInsets);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// Rola até o item e exige que ele caiba inteiro na área rolável.
Future<void> _expectFullyReachable(WidgetTester tester, Finder item) async {
  // A lista monta sob demanda: em tela baixa é preciso rolar até o item.
  await tester.scrollUntilVisible(
    item,
    40,
    scrollable: find
        .descendant(
          of: find.byType(CustomScrollView),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  final scrollable = find
      .ancestor(of: item, matching: find.byType(Scrollable))
      .evaluate();
  expect(item, findsOneWidget);
  await tester.ensureVisible(item);
  await tester.pumpAndSettle();
  final area = tester.getRect(
    find.byElementPredicate((element) => element == scrollable.first),
  );
  final bounds = tester.getRect(item);
  expect(bounds.top, greaterThanOrEqualTo(area.top - 0.5));
  expect(bounds.bottom, lessThanOrEqualTo(area.bottom + 0.5));
  expect(item.hitTestable(), findsOneWidget);
}

void main() {
  for (final screen in _screens) {
    testWidgets('seleção utilizável em $screen', (tester) async {
      final library = await openTrackPicker(tester, source: _longTitles());
      _resize(tester, screen);
      await tester.pumpAndSettle();

      await _expectFullyReachable(tester, pickerTrack('a'));
      await tapAndSettle(tester, pickerTrack('a'));
      final (_, height, keyboard, _) = screen;
      final confirm = height - keyboard < compactPickerHeight
          ? find.byTooltip('Adicionar 1 faixa')
          : find.text('Adicionar 1 faixa');
      expect(confirm.hitTestable(), findsOneWidget);
      await tapAndSettle(tester, confirm);

      expect(library.tracksByPlaylist['f'], ['a']);
    });
  }

  for (final screen in const [
    (800.0, 360.0, 0.0, 1.0),
    (640.0, 360.0, 0.0, 1.3),
    (320.0, 640.0, 0.0, 2.0),
  ]) {
    testWidgets('playlist aberta mostra uma faixa inteira em $screen', (
      tester,
    ) async {
      await openTrackPicker(
        tester,
        source: _longTitles(),
        alreadyAdded: ['a', 'b'],
        insideShell: true,
      );
      await tapAndSettle(tester, find.byType(BackButton));
      _resize(tester, screen);
      await tester.pumpAndSettle();

      final track = find.textContaining('estreita a');
      await _expectFullyReachable(
        tester,
        find.ancestor(of: track, matching: find.byType(ListTile)),
      );
    });
  }
}
