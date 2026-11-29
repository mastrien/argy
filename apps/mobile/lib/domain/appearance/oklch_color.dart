import 'dart:math' as math;

/// Cor no espaço usado por `smoothuiTheme.css`, para os tokens serem copiados
/// do Desktop sem conversão manual.
final class OklchColor {
  const OklchColor(this.lightness, this.chroma, this.hueDegrees);

  static const OklchColor white = OklchColor(1, 0, 0);

  final double lightness;
  final double chroma;
  final double hueDegrees;

  // Fora do gamut sRGB cada canal é cortado em [0, 1].
  int toArgb32() {
    final radians = hueDegrees * math.pi / 180;
    final a = chroma * math.cos(radians);
    final b = chroma * math.sin(radians);
    final long = _cube(lightness + 0.3963377774 * a + 0.2158037573 * b);
    final medium = _cube(lightness - 0.1055613458 * a - 0.0638541728 * b);
    final short = _cube(lightness - 0.0894841775 * a - 1.2914855480 * b);
    final red =
        4.0767416621 * long - 3.3077115913 * medium + 0.2309699292 * short;
    final green =
        -1.2684380046 * long + 2.6097574011 * medium - 0.3413193965 * short;
    final blue =
        -0.0041960863 * long - 0.7034186147 * medium + 1.7076147010 * short;
    return 0xFF000000 |
        (_encodeChannel(red) << 16) |
        (_encodeChannel(green) << 8) |
        _encodeChannel(blue);
  }

  static double _cube(double value) => value * value * value;

  static int _encodeChannel(double linear) {
    final clipped = linear.clamp(0.0, 1.0);
    final encoded = clipped <= 0.0031308
        ? 12.92 * clipped
        : 1.055 * math.pow(clipped, 1 / 2.4) - 0.055;
    return (encoded * 255).round();
  }

  @override
  bool operator ==(Object other) =>
      other is OklchColor &&
      other.lightness == lightness &&
      other.chroma == chroma &&
      other.hueDegrees == hueDegrees;

  @override
  int get hashCode => Object.hash(lightness, chroma, hueDegrees);

  @override
  String toString() => 'oklch($lightness $chroma $hueDegrees)';
}
