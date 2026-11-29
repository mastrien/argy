import 'dart:io';

import 'package:argy/domain/appearance/argy_accent_color.dart';
import 'package:argy/domain/appearance/argy_accent_color_tokens.dart';
import 'package:argy/domain/appearance/argy_base_color_tokens.dart';
import 'package:argy/domain/appearance/oklch_color.dart';
import 'package:flutter_test/flutter_test.dart';

const String _desktopSource = '../desktop/src';

Map<String, String> _cssDeclarations(String css, String selectorLine) {
  final start = css.indexOf('\n$selectorLine {\n');
  expect(start, isNonNegative, reason: selectorLine);
  final block = css.substring(start, css.indexOf('\n}', start + 1));
  return {
    for (final match in RegExp(r'--([a-z0-9-]+):\s*([^;]+);').allMatches(block))
      match.group(1)!: match.group(2)!.trim(),
  };
}

OklchColor _parseCssColor(String value) {
  if (value == '#ffffff') return OklchColor.white;
  final parts = RegExp(
    r'^oklch\(([\d.]+) ([\d.]+) ([\d.]+)\)$',
  ).firstMatch(value);
  expect(parts, isNotNull, reason: value);
  double part(int index) => double.parse(parts!.group(index)!);
  return OklchColor(part(1), part(2), part(3));
}

void main() {
  final css = File(
    '$_desktopSource/styles/smoothuiTheme.css',
  ).readAsStringSync().replaceAll('\r\n', '\n');

  for (final (mode, tokens) in [
    ('light', lightBaseColorTokens),
    ('dark', darkBaseColorTokens),
  ]) {
    test('tokens base do tema $mode espelham o CSS do Desktop', () {
      final declarations = _cssDeclarations(css, '.$mode');

      for (final MapEntry(:key, :value) in tokens.entries) {
        expect(value, _parseCssColor(declarations[key]!), reason: key);
      }
    });
  }

  for (final (mode, tokens) in [
    ('light', lightAccentColorTokens),
    ('dark', darkAccentColorTokens),
  ]) {
    test('as 7 cores no tema $mode espelham o CSS do Desktop', () {
      expect(tokens.keys, ArgyAccentColor.values);
      for (final accent in ArgyAccentColor.values) {
        final declarations = _cssDeclarations(
          css,
          '[data-accent="${accent.name}"] .$mode',
        );
        final actual = tokens[accent]!;
        final pairs = {
          'brand': actual.brand,
          'brand-secondary': actual.brandSecondary,
          'brand-ink': actual.brandInk,
          'on-brand': actual.onBrand,
        };
        for (final MapEntry(:key, :value) in pairs.entries) {
          expect(
            value,
            _parseCssColor(declarations[key]!),
            reason: '${accent.name} $key',
          );
        }
      }
    });
  }

  test('rótulos e amostras das cores espelham o Desktop', () {
    final domain = File(
      '$_desktopSource/domain/mediaCategorization.ts',
    ).readAsStringSync();
    final desktopOptions = RegExp(
      r'\{ id: "(\w+)", label: "(\w+)", swatchHex: "#(\w{6})" \}',
    ).allMatches(domain);

    expect(
      [
        for (final accent in ArgyAccentColor.values)
          (accent.name, accent.label, accent.swatchArgb),
      ],
      [
        for (final match in desktopOptions)
          (
            match.group(1),
            match.group(2),
            0xFF000000 | int.parse(match.group(3)!, radix: 16),
          ),
      ],
    );
  });
}
