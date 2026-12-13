import '../media/media_category.dart';
import '../media/media_source_provider.dart';
import '../stats/listening_record.dart';

/// Os mesmos limites do computador (sync_listening.rs).
const int maxSyncListeningRecords = 20000;
const int _maxIdUnits = 100;

/// Curto o bastante para o histórico inteiro caber num envio.
const int _maxSentTextUnits = 200;

final RegExp _dayKey = RegExp(r'^\d{4}-\d{2}-\d{2}$');

bool _isStorable(String day, String mediaId, int listenedMs) =>
    _dayKey.hasMatch(day) &&
    mediaId.isNotEmpty &&
    mediaId.length <= _maxIdUnits &&
    listenedMs >= 0;

/// O corpo do envio. Um registro que o computador recusaria fica de fora, para
/// não derrubar os outros.
Map<String, Object?> encodeSyncListening(
  String deviceId,
  List<ListeningRecord> records,
) => {
  'deviceId': deviceId,
  'records': [
    for (final record in records.take(maxSyncListeningRecords))
      if (_isStorable(record.day, record.mediaId, record.listenedMs))
        {
          'day': record.day,
          'mediaId': record.mediaId,
          'title': _clipped(record.title),
          'author': _clipped(record.author),
          'sourceProvider': record.provider.storedValue,
          'category': record.category.name,
          'listenedMs': record.listenedMs,
        },
  ],
};

String _clipped(String text) {
  if (text.length <= _maxSentTextUnits) return text;
  // Sem cortar um par substituto ao meio.
  final splitsPair =
      (text.codeUnitAt(_maxSentTextUnits - 1) & 0xFC00) == 0xD800;
  return text.substring(0, _maxSentTextUnits - (splitsPair ? 1 : 0));
}

/// As escutas do computador. Lança [FormatException] no que não esperar.
List<ListeningRecord> parseSyncListening(Object? json) {
  if (json case {
    'records': final List<Object?> records,
  } when records.length <= maxSyncListeningRecords) {
    return [for (final record in records) _parseRecord(record)];
  }
  throw const FormatException('não são escutas do Argy');
}

ListeningRecord _parseRecord(Object? json) {
  if (json case {
    'day': final String day,
    'mediaId': final String mediaId,
    'title': final String title,
    'author': final String author,
    'sourceProvider': final String provider,
    'category': final String category,
    'listenedMs': final int listenedMs,
  } when _isStorable(day, mediaId, listenedMs)) {
    return ListeningRecord(
      day: day,
      mediaId: mediaId,
      title: title,
      author: author,
      provider: MediaSourceProvider.parseStoredValue(provider),
      category: MediaCategory.parseStoredValue(category),
      listenedMs: listenedMs,
    );
  }
  throw const FormatException('escuta inválida');
}
