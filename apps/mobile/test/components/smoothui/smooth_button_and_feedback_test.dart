import 'package:argy/components/smoothui/smooth_alert.dart';
import 'package:argy/components/smoothui/smooth_badge.dart';
import 'package:argy/components/smoothui/smooth_button.dart';
import 'package:argy/domain/appearance/argy_accent_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/pump_with_argy_theme.dart';

Color? _textColor(WidgetTester tester, String text) =>
    tester.widget<Text>(find.text(text)).style?.color;

void main() {
  for (final brightness in Brightness.values) {
    final theme = brightness.name;

    testWidgets('botão usa onBrand de cada cor no tema $theme', (tester) async {
      for (final accent in ArgyAccentColor.values) {
        await pumpWithArgyTheme(
          tester,
          SmoothButton(label: 'Baixar', onPressed: () {}),
          brightness: brightness,
          accent: accent,
        );

        expect(
          _textColor(tester, 'Baixar'),
          paletteFor(brightness, accent).onBrand,
          reason: accent.name,
        );
      }
    });

    testWidgets('alertas e badges renderizam no tema $theme', (tester) async {
      await pumpWithArgyTheme(
        tester,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final variant in SmoothAlertVariant.values)
              SmoothAlert(
                variant: variant,
                title: 'alerta ${variant.name}',
                description: 'detalhe ${variant.name}',
              ),
            for (final variant in SmoothBadgeVariant.values)
              SmoothBadge(label: 'badge ${variant.name}', variant: variant),
          ],
        ),
        brightness: brightness,
      );

      expect(find.text('detalhe destructive'), findsOneWidget);
      expect(
        _textColor(tester, 'badge destructive'),
        paletteFor(brightness).destructiveInk,
      );
      expect(tester.takeException(), isNull);
    });
  }

  test('fundos claros pedem texto escuro sobre a cor de destaque', () {
    final darkText = {
      (Brightness.light, ArgyAccentColor.yellow),
      (Brightness.dark, ArgyAccentColor.yellow),
      (Brightness.dark, ArgyAccentColor.green),
      (Brightness.dark, ArgyAccentColor.orange),
    };

    for (final brightness in Brightness.values) {
      for (final accent in ArgyAccentColor.values) {
        final onBrand = paletteFor(brightness, accent).onBrand;
        expect(
          onBrand.computeLuminance() < 0.1,
          darkText.contains((brightness, accent)),
          reason: '${brightness.name} ${accent.name}',
        );
      }
    }
  });

  testWidgets('botão habilitado dispara o toque', (tester) async {
    var taps = 0;
    await pumpWithArgyTheme(
      tester,
      SmoothButton(label: 'Ok', onPressed: () => taps++),
    );

    await tester.tap(find.text('Ok'));

    expect(taps, 1);
  });

  testWidgets('botão carregando mostra spinner e ignora toques', (
    tester,
  ) async {
    var taps = 0;
    await pumpWithArgyTheme(
      tester,
      SmoothButton(label: 'Ok', isLoading: true, onPressed: () => taps++),
    );

    await tester.tap(find.byType(SmoothButton), warnIfMissed: false);

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(taps, 0);
  });

  testWidgets('botão desabilitado usa a cor apagada', (tester) async {
    await pumpWithArgyTheme(
      tester,
      const SmoothButton(label: 'Ok', onPressed: null),
    );

    expect(
      _textColor(tester, 'Ok'),
      paletteFor(Brightness.dark).mutedForeground.withValues(alpha: 0.6),
    );
  });
}
