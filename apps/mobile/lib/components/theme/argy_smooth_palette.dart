import 'package:flutter/material.dart';

import '../../domain/appearance/argy_accent_color.dart';
import '../../domain/appearance/argy_accent_color_tokens.dart';
import '../../domain/appearance/argy_base_color_tokens.dart';
import '../../domain/appearance/oklch_color.dart';

enum ArgyColorRole {
  background('background'),
  foreground('foreground'),
  card('card'),
  cardForeground('card-foreground'),
  primary('primary'),
  primaryForeground('primary-foreground'),
  secondary('secondary'),
  secondaryForeground('secondary-foreground'),
  muted('muted'),
  mutedForeground('muted-foreground'),
  border('border'),
  ring('ring'),
  destructive('destructive'),
  destructiveFg('destructive-fg'),
  destructiveInk('destructive-ink'),
  amber('amber'),
  amberFg('amber-fg'),
  amberInk('amber-ink'),
  blue('blue'),
  blueFg('blue-fg'),
  blueInk('blue-ink'),
  green('green'),
  greenFg('green-fg'),
  greenInk('green-ink'),
  brand('brand'),
  brandSecondary('brand-secondary'),
  brandInk('brand-ink'),
  onBrand('on-brand');

  const ArgyColorRole(this.cssName);

  final String cssName;
}

Color _toColor(OklchColor token) => Color(token.toArgb32());

@immutable
class ArgySmoothPalette extends ThemeExtension<ArgySmoothPalette> {
  const ArgySmoothPalette._(this._colors);

  factory ArgySmoothPalette.resolve({
    required Brightness brightness,
    required ArgyAccentColor accent,
  }) {
    final isDark = brightness == Brightness.dark;
    final base = isDark ? darkBaseColorTokens : lightBaseColorTokens;
    final tokens = (isDark ? darkAccentColorTokens : lightAccentColorTokens);
    final accentTokens = tokens[accent]!;
    final brandColors = {
      ArgyColorRole.brand: accentTokens.brand,
      ArgyColorRole.brandSecondary: accentTokens.brandSecondary,
      ArgyColorRole.brandInk: accentTokens.brandInk,
      ArgyColorRole.onBrand: accentTokens.onBrand,
    };
    return ArgySmoothPalette._({
      for (final role in ArgyColorRole.values)
        role: _toColor(brandColors[role] ?? base[role.cssName]!),
    });
  }

  static ArgySmoothPalette of(BuildContext context) =>
      Theme.of(context).extension<ArgySmoothPalette>()!;

  final Map<ArgyColorRole, Color> _colors;

  Color operator [](ArgyColorRole role) => _colors[role]!;

  Color get background => this[ArgyColorRole.background];
  Color get foreground => this[ArgyColorRole.foreground];
  Color get card => this[ArgyColorRole.card];
  Color get primary => this[ArgyColorRole.primary];
  Color get primaryForeground => this[ArgyColorRole.primaryForeground];
  Color get secondary => this[ArgyColorRole.secondary];
  Color get mutedForeground => this[ArgyColorRole.mutedForeground];
  Color get border => this[ArgyColorRole.border];
  Color get brand => this[ArgyColorRole.brand];
  Color get brandSecondary => this[ArgyColorRole.brandSecondary];
  Color get brandInk => this[ArgyColorRole.brandInk];
  Color get onBrand => this[ArgyColorRole.onBrand];
  Color get destructive => this[ArgyColorRole.destructive];
  Color get destructiveFg => this[ArgyColorRole.destructiveFg];
  Color get destructiveInk => this[ArgyColorRole.destructiveInk];
  Color get amber => this[ArgyColorRole.amber];
  Color get amberInk => this[ArgyColorRole.amberInk];
  Color get blue => this[ArgyColorRole.blue];
  Color get blueInk => this[ArgyColorRole.blueInk];
  Color get green => this[ArgyColorRole.green];
  Color get greenInk => this[ArgyColorRole.greenInk];

  @override
  ArgySmoothPalette copyWith({Map<ArgyColorRole, Color>? overrides}) =>
      ArgySmoothPalette._({..._colors, ...?overrides});

  @override
  ArgySmoothPalette lerp(ArgySmoothPalette? other, double t) {
    if (other == null) return this;
    return ArgySmoothPalette._({
      for (final role in ArgyColorRole.values)
        role: Color.lerp(this[role], other[role], t)!,
    });
  }
}
