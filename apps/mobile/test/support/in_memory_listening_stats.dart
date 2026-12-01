import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/stats/listening_record.dart';
import 'package:argy/services/listening_stats_port.dart';

class InMemoryListeningStats implements ListeningStatsPort {
  final Map<(String, String), ListeningRecord> _byDayAndMedia = {};
  final List<ListeningRecord> additions = [];
  bool failsOnWrite = false;
  bool failsOnRead = false;

  List<ListeningRecord> get all => _byDayAndMedia.values.toList();

  @override
  Future<void> addListening(ListeningRecord record) async {
    if (failsOnWrite) throw const ArgyPersistenceError('banco indisponível');
    additions.add(record);
    final key = (record.day, record.mediaId);
    final known = _byDayAndMedia[key];
    _byDayAndMedia[key] = ListeningRecord(
      day: record.day,
      mediaId: record.mediaId,
      title: record.title,
      author: record.author,
      provider: record.provider,
      category: record.category,
      listenedMs: record.listenedMs + (known?.listenedMs ?? 0),
    );
  }

  @override
  Future<List<ListeningRecord>> listFrom(String? firstDay) async {
    if (failsOnRead) throw const ArgyPersistenceError('leitura falhou');
    return [
      for (final record in _byDayAndMedia.values)
        if (firstDay == null || record.day.compareTo(firstDay) >= 0) record,
    ];
  }

  @override
  Future<void> clear() async => _byDayAndMedia.clear();
}
