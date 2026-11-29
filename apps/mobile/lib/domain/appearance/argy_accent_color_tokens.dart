// Espelho dos blocos `[data-accent]` de smoothuiTheme.css, na ordem
// brand, brand-secondary, brand-ink, on-brand.
import 'argy_accent_color.dart';
import 'oklch_color.dart';

typedef AccentColorTokens = ({
  OklchColor brand,
  OklchColor brandSecondary,
  OklchColor brandInk,
  OklchColor onBrand,
});

const Map<ArgyAccentColor, AccentColorTokens> lightAccentColorTokens = {
  ArgyAccentColor.pink: (
    brand: OklchColor(0.62, 0.21, 352.53),
    brandSecondary: OklchColor(0.55, 0.21, 354.31),
    brandInk: OklchColor(0.54, 0.2, 352.53),
    onBrand: OklchColor.white,
  ),
  ArgyAccentColor.green: (
    brand: OklchColor(0.57, 0.17, 152),
    brandSecondary: OklchColor(0.5, 0.17, 152),
    brandInk: OklchColor(0.45, 0.15, 152),
    onBrand: OklchColor.white,
  ),
  ArgyAccentColor.orange: (
    brand: OklchColor(0.64, 0.2, 42),
    brandSecondary: OklchColor(0.57, 0.2, 40),
    brandInk: OklchColor(0.52, 0.18, 42),
    onBrand: OklchColor.white,
  ),
  ArgyAccentColor.yellow: (
    brand: OklchColor(0.79, 0.16, 88),
    brandSecondary: OklchColor(0.72, 0.16, 86),
    brandInk: OklchColor(0.52, 0.13, 85),
    onBrand: OklchColor(0.18, 0.03, 85),
  ),
  ArgyAccentColor.red: (
    brand: OklchColor(0.58, 0.22, 25),
    brandSecondary: OklchColor(0.51, 0.22, 25),
    brandInk: OklchColor(0.5, 0.2, 25),
    onBrand: OklchColor.white,
  ),
  ArgyAccentColor.blue: (
    brand: OklchColor(0.56, 0.2, 256),
    brandSecondary: OklchColor(0.49, 0.2, 256),
    brandInk: OklchColor(0.48, 0.19, 256),
    onBrand: OklchColor.white,
  ),
  ArgyAccentColor.purple: (
    brand: OklchColor(0.58, 0.22, 302),
    brandSecondary: OklchColor(0.51, 0.22, 302),
    brandInk: OklchColor(0.49, 0.2, 302),
    onBrand: OklchColor.white,
  ),
};

const Map<ArgyAccentColor, AccentColorTokens> darkAccentColorTokens = {
  ArgyAccentColor.pink: (
    brand: OklchColor(0.72, 0.2, 352.53),
    brandSecondary: OklchColor(0.66, 0.21, 354.31),
    brandInk: OklchColor(0.72, 0.2, 352.53),
    onBrand: OklchColor.white,
  ),
  ArgyAccentColor.green: (
    brand: OklchColor(0.73, 0.17, 152),
    brandSecondary: OklchColor(0.66, 0.17, 152),
    brandInk: OklchColor(0.76, 0.16, 152),
    onBrand: OklchColor(0.17, 0.03, 152),
  ),
  ArgyAccentColor.orange: (
    brand: OklchColor(0.74, 0.18, 45),
    brandSecondary: OklchColor(0.67, 0.19, 43),
    brandInk: OklchColor(0.77, 0.16, 45),
    onBrand: OklchColor(0.18, 0.03, 45),
  ),
  ArgyAccentColor.yellow: (
    brand: OklchColor(0.83, 0.16, 88),
    brandSecondary: OklchColor(0.76, 0.16, 86),
    brandInk: OklchColor(0.84, 0.15, 88),
    onBrand: OklchColor(0.18, 0.03, 85),
  ),
  ArgyAccentColor.red: (
    brand: OklchColor(0.66, 0.21, 25),
    brandSecondary: OklchColor(0.59, 0.22, 25),
    brandInk: OklchColor(0.74, 0.18, 25),
    onBrand: OklchColor.white,
  ),
  ArgyAccentColor.blue: (
    brand: OklchColor(0.66, 0.19, 256),
    brandSecondary: OklchColor(0.58, 0.2, 256),
    brandInk: OklchColor(0.74, 0.16, 256),
    onBrand: OklchColor.white,
  ),
  ArgyAccentColor.purple: (
    brand: OklchColor(0.69, 0.21, 302),
    brandSecondary: OklchColor(0.62, 0.21, 302),
    brandInk: OklchColor(0.76, 0.17, 302),
    onBrand: OklchColor.white,
  ),
};
