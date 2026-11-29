enum ArgyAccentColor {
  pink('Rosa', 0xFFEC4899),
  green('Verde', 0xFF10B981),
  orange('Laranja', 0xFFF97316),
  yellow('Amarelo', 0xFFEAB308),
  red('Vermelho', 0xFFEF4444),
  blue('Azul', 0xFF3B82F6),
  purple('Roxo', 0xFFA855F7);

  const ArgyAccentColor(this.label, this.swatchArgb);

  final String label;
  final int swatchArgb;

  static ArgyAccentColor parseStoredValue(String? raw) =>
      values.asNameMap()[raw] ?? pink;
}
