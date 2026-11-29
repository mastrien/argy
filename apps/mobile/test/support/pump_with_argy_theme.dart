import 'package:argy/components/theme/argy_smooth_palette.dart';
import 'package:argy/components/theme/build_argy_theme.dart';
import 'package:argy/domain/appearance/argy_accent_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> pumpWithArgyTheme(
  WidgetTester tester,
  Widget child, {
  Brightness brightness = Brightness.dark,
  ArgyAccentColor accent = ArgyAccentColor.pink,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildArgyTheme(brightness: brightness, accent: accent),
      home: Scaffold(body: Center(child: child)),
    ),
  );
  // A troca de tema do MaterialApp é animada.
  await tester.pump(const Duration(milliseconds: 300));
}

ArgySmoothPalette paletteFor(
  Brightness brightness, [
  ArgyAccentColor accent = ArgyAccentColor.pink,
]) => ArgySmoothPalette.resolve(brightness: brightness, accent: accent);
