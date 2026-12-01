import '../media/media_category.dart';
import '../media/media_source_provider.dart';
import 'listening_record.dart';

enum StatsRange {
  week('7 dias', 7),
  month('30 dias', 30),
  all('Tudo', null);

  const StatsRange(this.label, this.days);

  final String label;

  /// `null` quando vale todo o histórico.
  final int? days;

  /// Primeiro dia incluído, ou `null` para todo o histórico.
  String? firstDayKey(DateTime now) {
    final length = days;
    if (length == null) return null;
    final today = DateTime(now.year, now.month, now.day);
    return dayKeyOf(DateTime(today.year, today.month, today.day - length + 1));
  }
}

final class ChartBucket {
  const ChartBucket({
    required this.label,
    required this.listenedMs,
    required this.showsLabel,
  });

  final String label;
  final int listenedMs;
  final bool showsLabel;
}

final class RankedTotal {
  const RankedTotal({
    required this.label,
    required this.listenedMs,
    this.detail,
  });

  final String label;
  final String? detail;
  final int listenedMs;
}

final class ListeningSummary {
  const ListeningSummary({
    required this.totalMs,
    required this.activeDays,
    required this.buckets,
    required this.byProvider,
    required this.byCategory,
    required this.topTracks,
  });

  final int totalMs;
  final int activeDays;
  final List<ChartBucket> buckets;
  final List<RankedTotal> byProvider;
  final List<RankedTotal> byCategory;
  final List<RankedTotal> topTracks;

  bool get isEmpty => totalMs == 0;
}

const int topTracksLimit = 5;
const int maxMonthlyBuckets = 12;
const List<String> _weekdayLetters = ['S', 'T', 'Q', 'Q', 'S', 'S', 'D'];
const List<String> _monthLetters = [
  'jan',
  'fev',
  'mar',
  'abr',
  'mai',
  'jun',
  'jul',
  'ago',
  'set',
  'out',
  'nov',
  'dez',
];

String providerLabel(MediaSourceProvider provider) => switch (provider) {
  MediaSourceProvider.youtube => 'YouTube',
  MediaSourceProvider.googleDrive => 'Google Drive',
};

String categoryLabel(MediaCategory category) => switch (category) {
  MediaCategory.music => 'Músicas',
  MediaCategory.podcast => 'Podcasts',
};

/// `1 h 05 min`, `12 min` ou `menos de 1 min`.
String formatListeningDuration(int milliseconds) {
  final minutes = milliseconds ~/ 60000;
  if (minutes < 1) return milliseconds <= 0 ? '0 min' : 'menos de 1 min';
  if (minutes < 60) return '$minutes min';
  final rest = (minutes % 60).toString().padLeft(2, '0');
  return '${minutes ~/ 60} h $rest min';
}

/// `records` já vêm filtrados pelo período; `now` define o fim dos gráficos.
ListeningSummary summarizeListening(
  List<ListeningRecord> allRecords,
  StatsRange range,
  DateTime now,
) {
  // Um relógio corrigido para trás deixa registros "do futuro": ficariam nos
  // totais, mas nunca numa barra.
  final today = dayKeyOf(now);
  final records = [
    for (final record in allRecords)
      if (record.day.compareTo(today) <= 0) record,
  ];
  final perDay = <String, int>{};
  for (final record in records) {
    perDay[record.day] = (perDay[record.day] ?? 0) + record.listenedMs;
  }
  return ListeningSummary(
    totalMs: perDay.values.fold(0, (sum, ms) => sum + ms),
    activeDays: perDay.values.where((ms) => ms > 0).length,
    buckets: range == StatsRange.all
        ? _monthlyBuckets(perDay, now)
        : _dailyBuckets(perDay, range.days!, now),
    byProvider: _rank(records, (record) => providerLabel(record.provider)),
    byCategory: _rank(records, (record) => categoryLabel(record.category)),
    topTracks: _topTracks(records),
  );
}

List<ChartBucket> _dailyBuckets(
  Map<String, int> perDay,
  int length,
  DateTime now,
) {
  final today = DateTime(now.year, now.month, now.day);
  return [
    for (var offset = length - 1; offset >= 0; offset--)
      _dailyBucket(
        perDay,
        DateTime(today.year, today.month, today.day - offset),
        showsLabel: length <= 7 || offset % 5 == 0,
        weekdayLabel: length <= 7,
      ),
  ];
}

ChartBucket _dailyBucket(
  Map<String, int> perDay,
  DateTime day, {
  required bool showsLabel,
  required bool weekdayLabel,
}) => ChartBucket(
  label: weekdayLabel ? _weekdayLetters[day.weekday - 1] : day.day.toString(),
  listenedMs: perDay[dayKeyOf(day)] ?? 0,
  showsLabel: showsLabel,
);

List<ChartBucket> _monthlyBuckets(Map<String, int> perDay, DateTime now) {
  final perMonth = <String, int>{};
  for (final entry in perDay.entries) {
    final month = entry.key.substring(0, 7);
    perMonth[month] = (perMonth[month] ?? 0) + entry.value;
  }
  return [
    for (var back = maxMonthlyBuckets - 1; back >= 0; back--)
      _monthlyBucket(perMonth, DateTime(now.year, now.month - back)),
  ];
}

ChartBucket _monthlyBucket(Map<String, int> perMonth, DateTime month) {
  final key = dayKeyOf(month).substring(0, 7);
  return ChartBucket(
    label: _monthLetters[month.month - 1],
    listenedMs: perMonth[key] ?? 0,
    showsLabel: true,
  );
}

List<RankedTotal> _rank(
  List<ListeningRecord> records,
  String Function(ListeningRecord record) labelOf,
) {
  final totals = <String, int>{};
  for (final record in records) {
    totals.update(
      labelOf(record),
      (ms) => ms + record.listenedMs,
      ifAbsent: () => record.listenedMs,
    );
  }
  return _sorted([
    for (final entry in totals.entries)
      RankedTotal(label: entry.key, listenedMs: entry.value),
  ]);
}

List<RankedTotal> _topTracks(List<ListeningRecord> records) {
  final byTrack = <String, ({ListeningRecord latest, int ms})>{};
  for (final record in records) {
    final known = byTrack[record.mediaId];
    final isNewer = known == null || record.day.compareTo(known.latest.day) > 0;
    byTrack[record.mediaId] = (
      latest: isNewer ? record : known.latest,
      ms: (known?.ms ?? 0) + record.listenedMs,
    );
  }
  return _sorted([
    for (final entry in byTrack.values)
      RankedTotal(
        label: entry.latest.title,
        detail: entry.latest.author.isEmpty ? null : entry.latest.author,
        listenedMs: entry.ms,
      ),
  ]).take(topTracksLimit).toList();
}

// Empate resolvido pelo nome, para a ordem não mudar entre aberturas da tela.
List<RankedTotal> _sorted(List<RankedTotal> totals) =>
    totals.where((total) => total.listenedMs > 0).toList()..sort((a, b) {
      final byTime = b.listenedMs.compareTo(a.listenedMs);
      return byTime != 0 ? byTime : a.label.compareTo(b.label);
    });
