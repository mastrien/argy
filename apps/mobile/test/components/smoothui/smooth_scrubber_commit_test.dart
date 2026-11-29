import 'package:argy/components/smoothui/smooth_scrubber.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/pump_with_argy_theme.dart';

void main() {
  testWidgets('depois de soltar, fica no ponto escolhido até a posição mudar', (
    tester,
  ) async {
    final seeks = <double>[];
    var current = 10.0;
    late StateSetter rebuild;
    await pumpWithArgyTheme(
      tester,
      StatefulBuilder(
        builder: (context, setState) {
          rebuild = setState;
          return SmoothScrubber(
            currentSeconds: current,
            durationSeconds: 100,
            onSeek: seeks.add,
          );
        },
      ),
    );

    await tester.drag(find.byType(Slider), const Offset(120, 0));
    await tester.pumpAndSettle();

    expect(seeks, hasLength(1));
    expect(seeks.single, greaterThan(10));
    expect(tester.widget<Slider>(find.byType(Slider)).value, seeks.single);

    rebuild(() => current = seeks.single + 1);
    await tester.pumpAndSettle();

    expect(tester.widget<Slider>(find.byType(Slider)).value, current);
  });
}
