import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:argy/domain/stats/listening_record.dart';
import 'package:argy/domain/sync/sync_listening_wire.dart';
import 'package:flutter_test/flutter_test.dart';

ListeningRecord _record({
  String day = '2026-12-01',
  String mediaId = 'm1',
  String title = 'T',
}) => ListeningRecord(
  day: day,
  mediaId: mediaId,
  title: title,
  author: 'A',
  provider: MediaSourceProvider.googleDrive,
  category: MediaCategory.podcast,
  listenedMs: 5,
);

void main() {
  test('o que se envia volta igual', () {
    final body = encodeSyncListening('cel', [_record()]);

    final parsed = parseSyncListening(body).single;

    expect(body['deviceId'], 'cel');
    expect(
      (parsed.day, parsed.mediaId, parsed.title),
      ('2026-12-01', 'm1', 'T'),
    );
    expect(parsed.provider, MediaSourceProvider.googleDrive);
    expect((parsed.category, parsed.listenedMs), (MediaCategory.podcast, 5));
  });

  test('registro que o PC recusaria fica fora do envio', () {
    final body = encodeSyncListening('cel', [
      _record(day: 'ontem'),
      _record(mediaId: ''),
      _record(mediaId: 'x' * 101),
      _record(mediaId: 'bom'),
    ]);

    expect(parseSyncListening(body).single.mediaId, 'bom');
  });

  test('título longo é cortado sem partir um par substituto', () {
    final body = encodeSyncListening('cel', [
      _record(title: '${'a' * 199}\u{1F3B5}fim'),
    ]);

    expect(parseSyncListening(body).single.title, 'a' * 199);
  });

  test('resposta fora do esperado é recusada', () {
    final invalid = <Object?>[
      null,
      <String, Object?>{},
      {
        'records': [<String, Object?>{}],
      },
      {'records': List<Object?>.filled(maxSyncListeningRecords + 1, null)},
    ];

    for (final json in invalid) {
      expect(() => parseSyncListening(json), throwsFormatException);
    }
  });
}
