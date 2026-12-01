import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:argy/domain/stats/listening_record.dart';
import 'package:argy/domain/stats/listening_summary.dart';
import 'package:flutter_test/flutter_test.dart';

// Terça-feira.
final DateTime _now = DateTime(2026, 12, 1, 15, 30);

ListeningRecord _record(
  String day,
  String mediaId,
  int minutes, {
  String? title,
  String author = 'Autor',
  MediaSourceProvider provider = MediaSourceProvider.youtube,
  MediaCategory category = MediaCategory.music,
}) => ListeningRecord(
  day: day,
  mediaId: mediaId,
  title: title ?? 'Faixa $mediaId',
  author: author,
  provider: provider,
  category: category,
  listenedMs: minutes * 60000,
);

void main() {
  group('formatListeningDuration', () {
    test('minutos, horas e o que é menor que um minuto', () {
      expect(formatListeningDuration(0), '0 min');
      expect(formatListeningDuration(1), 'menos de 1 min');
      expect(formatListeningDuration(59999), 'menos de 1 min');
      expect(formatListeningDuration(60000), '1 min');
      expect(formatListeningDuration(59 * 60000 + 59999), '59 min');
      expect(formatListeningDuration(60 * 60000), '1 h 00 min');
      expect(formatListeningDuration(125 * 60000), '2 h 05 min');
    });
  });

  group('períodos', () {
    test('o primeiro dia inclui hoje e vira o mês e o ano', () {
      expect(StatsRange.week.firstDayKey(_now), '2026-11-25');
      expect(StatsRange.month.firstDayKey(_now), '2026-11-02');
      expect(StatsRange.week.firstDayKey(DateTime(2026, 1, 3)), '2025-12-28');
      expect(StatsRange.all.firstDayKey(_now), isNull);
    });

    test('dayKeyOf completa com zeros', () {
      expect(dayKeyOf(DateTime(2026, 3, 4, 23, 59)), '2026-03-04');
    });
  });

  group('barras', () {
    ListeningSummary week(List<ListeningRecord> records) =>
        summarizeListening(records, StatsRange.week, _now);

    test('sete dias terminando hoje, com a inicial do dia da semana', () {
      final buckets = week([_record('2026-12-01', 'a', 10)]).buckets;

      expect(buckets.map((b) => b.label).join(), 'QQSSDST');
      expect(buckets.every((b) => b.showsLabel), isTrue);
      expect(buckets.map((b) => b.listenedMs ~/ 60000), [0, 0, 0, 0, 0, 0, 10]);
    });

    test('soma faixas do mesmo dia e ignora dias fora da janela', () {
      final buckets = week([
        _record('2026-11-30', 'a', 5),
        _record('2026-11-30', 'b', 7),
        _record('2026-11-10', 'c', 99),
      ]).buckets;

      expect(buckets[5].listenedMs ~/ 60000, 12);
      expect(buckets.fold(0, (sum, b) => sum + b.listenedMs), 12 * 60000);
    });

    test('30 dias mostram o número do dia a cada cinco barras', () {
      final buckets = summarizeListening([], StatsRange.month, _now).buckets;

      expect(buckets, hasLength(30));
      expect(buckets.last.label, '1');
      expect(buckets.where((b) => b.showsLabel), hasLength(6));
      expect(buckets.last.showsLabel, isTrue);
      expect(buckets.first.label, '2');
    });

    test('tudo agrupa por mês nos últimos 12, com o mês atual por último', () {
      final summary = summarizeListening(
        [
          _record('2026-12-01', 'a', 3),
          _record('2026-12-01', 'b', 4),
          _record('2026-02-10', 'b', 5),
          _record('2024-01-01', 'c', 50),
        ],
        StatsRange.all,
        _now,
      );

      expect(summary.buckets, hasLength(12));
      expect(summary.buckets.last.label, 'dez');
      expect(summary.buckets.last.listenedMs ~/ 60000, 7);
      expect(summary.buckets.first.label, 'jan');
      expect(summary.buckets[1].label, 'fev');
      expect(summary.buckets[1].listenedMs ~/ 60000, 5);
      // O que é mais antigo que 12 meses entra nos totais, não no gráfico.
      expect(summary.totalMs ~/ 60000, 62);
    });
  });

  test('registros de dias futuros ficam fora dos totais e das barras', () {
    final summary = summarizeListening(
      [_record('2026-12-01', 'a', 10), _record('2026-12-09', 'b', 99)],
      StatsRange.all,
      _now,
    );

    expect(summary.totalMs ~/ 60000, 10);
    expect(summary.activeDays, 1);
    expect(summary.topTracks.single.label, 'Faixa a');
  });

  group('totais e rankings', () {
    // O registro mais antigo vem primeiro, para a ordem da lista não decidir
    // qual título aparece.
    final records = [
      _record('2026-11-30', 'a', 10, title: 'Nome antigo'),
      _record('2026-12-01', 'a', 30, author: ''),
      _record('2026-11-28', 'z', 0),
      _record(
        '2026-11-29',
        'b',
        25,
        provider: MediaSourceProvider.googleDrive,
        category: MediaCategory.podcast,
      ),
      _record('2026-11-29', 'z', 0),
    ];

    test('total, dias com reprodução e vazio', () {
      final summary = summarizeListening(records, StatsRange.week, _now);

      expect(summary.totalMs ~/ 60000, 65);
      expect(summary.activeDays, 3);
      expect(summary.isEmpty, isFalse);
      final empty = summarizeListening([], StatsRange.week, _now);
      expect(empty.isEmpty, isTrue);
      expect(empty.activeDays, 0);
      expect(empty.topTracks, isEmpty);
    });

    test('por origem e por categoria, do maior para o menor', () {
      final summary = summarizeListening(records, StatsRange.week, _now);

      expect(summary.byProvider.map((t) => (t.label, t.listenedMs ~/ 60000)), [
        ('YouTube', 40),
        ('Google Drive', 25),
      ]);
      expect(summary.byCategory.map((t) => (t.label, t.listenedMs ~/ 60000)), [
        ('Músicas', 40),
        ('Podcasts', 25),
      ]);
    });

    test('mais ouvidas: soma por faixa, título mais recente e sem zeradas', () {
      final top = summarizeListening(records, StatsRange.week, _now).topTracks;

      expect(top.map((t) => (t.label, t.listenedMs ~/ 60000)), [
        ('Faixa a', 40),
        ('Faixa b', 25),
      ]);
      expect(top.first.detail, isNull);
      expect(top.last.detail, 'Autor');
    });

    test('limita o ranking e desempata pelo nome', () {
      final many = [
        for (var i = 7; i >= 0; i--) _record('2026-12-01', 'm$i', 10),
      ];

      final top = summarizeListening(many, StatsRange.week, _now).topTracks;

      expect(top, hasLength(topTracksLimit));
      expect(top.map((t) => t.label), [
        'Faixa m0',
        'Faixa m1',
        'Faixa m2',
        'Faixa m3',
        'Faixa m4',
      ]);
    });
  });
}
