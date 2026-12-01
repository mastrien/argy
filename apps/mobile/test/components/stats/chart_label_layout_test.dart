import 'package:argy/components/stats/chart_label_layout.dart';
import 'package:argy/domain/stats/listening_summary.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

// Com a fonte Ahem do teste, cada caractere mede o tamanho da fonte em px.
const TextStyle _style = TextStyle(fontSize: 10);

List<ChartBucket> _buckets(
  int count, {
  required String Function(int index) label,
  required bool Function(int index) shown,
}) => [
  for (var i = 0; i < count; i++)
    ChartBucket(label: label(i), listenedMs: 1, showsLabel: shown(i)),
];

List<int> _visible(
  List<ChartBucket> buckets, {
  required double barWidth,
  TextScaler scaler = TextScaler.noScaling,
}) => visibleChartLabels(
  buckets,
  barWidth: barWidth,
  style: _style,
  textScaler: scaler,
  textDirection: TextDirection.ltr,
).toList()..sort();

void main() {
  final months = _buckets(12, label: (_) => 'jan', shown: (_) => true);
  final days = _buckets(
    30,
    label: (i) => '${i + 1}',
    shown: (i) => (29 - i) % 5 == 0,
  );

  test('tudo cabe: todos os rótulos pedidos aparecem', () {
    expect(_visible(months, barWidth: 40), List.generate(12, (i) => i));
  });

  test('não cabe: um a cada k, começando pelo mais recente', () {
    // "jan" mede 30 px; com 24 px por barra cabe um a cada dois.
    expect(_visible(months, barWidth: 24), [1, 3, 5, 7, 9, 11]);
    // Com fonte 2x o texto mede 60 px: um a cada três.
    expect(_visible(months, barWidth: 24, scaler: const TextScaler.linear(2)), [
      2,
      5,
      8,
      11,
    ]);
  });

  test('o último rótulo pedido nunca é descartado', () {
    for (final width in [4.0, 10.0, 24.0, 30.0]) {
      expect(_visible(months, barWidth: width).last, 11, reason: '$width');
    }
  });

  test('o espaço entre rótulos mantidos é suficiente', () {
    for (final width in [8.0, 14.0, 24.0, 33.0]) {
      final kept = _visible(months, barWidth: width);
      for (var i = 1; i < kept.length; i++) {
        final distance = (kept[i] - kept[i - 1]) * width;
        expect(distance, greaterThanOrEqualTo(30), reason: '$width');
      }
    }
  });

  test('rótulos já espaçados de cinco em cinco não são cortados à toa', () {
    // "26" mede 20 px; cinco barras de 9,6 px dão 48 px de espaço.
    expect(_visible(days, barWidth: 9.6), [4, 9, 14, 19, 24, 29]);
    // Com fonte 2x (40 px) ainda cabe.
    expect(_visible(days, barWidth: 9.6, scaler: const TextScaler.linear(2)), [
      4,
      9,
      14,
      19,
      24,
      29,
    ]);
  });

  test('exige uma folga mínima entre os rótulos', () {
    // "jan" mede 30 px: com 34 px por barra sobrariam 4 px, no limite.
    expect(_visible(months, barWidth: 34), List.generate(12, (i) => i));
    // Com 33 px sobrariam 3 px: um a cada dois.
    expect(_visible(months, barWidth: 33), [1, 3, 5, 7, 9, 11]);
  });

  test('o par de rótulos mais próximo é que decide', () {
    final uneven = _buckets(
      12,
      label: (_) => 'jan',
      shown: (i) => i == 0 || i == 1 || i == 10,
    );

    // Os rótulos 0 e 1 estão a uma barra de distância: 20 px não bastam.
    expect(_visible(uneven, barWidth: 20), [0, 10]);
  });

  test('o rótulo mais largo é que decide', () {
    final mixed = _buckets(
      4,
      label: (i) => i == 0 ? 'a' : 'janeiro',
      shown: (_) => true,
    );

    // "janeiro" mede 70 px; com 40 px por barra cabe um a cada dois.
    expect(_visible(mixed, barWidth: 40), [1, 3]);
  });

  test('sem rótulo pedido, ou só um, nada muda', () {
    final none = _buckets(5, label: (_) => 'x', shown: (_) => false);
    final one = _buckets(5, label: (_) => 'x', shown: (i) => i == 3);

    expect(_visible(none, barWidth: 1), isEmpty);
    expect(_visible(one, barWidth: 1), [3]);
  });
}
