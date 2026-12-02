import 'package:argy/adapters/downloads/media_tool_output_parsers.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/downloads/media_tool_arguments.dart';
import 'package:argy/domain/media/audio_duplicate_group.dart';
import 'package:argy/domain/media/audio_output_format.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:flutter_test/flutter_test.dart';

MediaItem _item(
  String id, {
  int createdAtEpochMs = 100,
  String? coverArtPath,
}) => MediaItem(
  id: id,
  title: 'Faixa $id',
  author: 'Autor',
  sourceUrl: 'https://youtu.be/$id',
  sourceProvider: MediaSourceProvider.youtube,
  durationSeconds: 180,
  category: MediaCategory.music,
  isCategoryManual: false,
  audioFormat: AudioOutputFormat.mp3,
  bitrateKbps: 320,
  filePath: '/music/$id.mp3',
  coverArtPath: coverArtPath,
  lastPositionSeconds: 0,
  createdAtEpochMs: createdAtEpochMs,
);

void main() {
  test(
    'buildFfmpegAudioStreamHashArguments mapeia apenas o stream de áudio',
    () {
      expect(buildFfmpegAudioStreamHashArguments('/music/a.mp3'), [
        '-v',
        'error',
        '-i',
        '/music/a.mp3',
        '-map',
        '0:a:0',
        '-c',
        'copy',
        '-f',
        'hash',
        '-',
      ]);
    },
  );

  test('parseFfmpegAudioHashOutput extrai SHA256 em minúsculas', () {
    final upper = 'A' * 64;
    expect(parseFfmpegAudioHashOutput('info\nSHA256=$upper\n'), 'a' * 64);
    final mixed = '0123456789abcdefABCDEF0123456789' * 2;
    expect(parseFfmpegAudioHashOutput('SHA256=$mixed'), mixed.toLowerCase());
  });

  test('parseFfmpegAudioHashOutput rejeita saída ausente ou malformada', () {
    for (final bad in ['', 'MD5=1234', 'SHA256=abc', 'SHA256=${'z' * 64}']) {
      expect(
        () => parseFfmpegAudioHashOutput(bad),
        throwsA(isA<ArgyToolExecutionError>()),
      );
    }
  });

  test('selectCanonicalMediaItem prioriza mais antiga, capa e id', () {
    expect(() => selectCanonicalMediaItem(const []), throwsArgumentError);

    final oldest = _item('b', createdAtEpochMs: 10);
    final newerWithCover = _item(
      'a',
      createdAtEpochMs: 20,
      coverArtPath: '/c.jpg',
    );
    expect(selectCanonicalMediaItem([newerWithCover, oldest]).id, 'b');

    final sameTimeNoCover = _item('a', createdAtEpochMs: 10);
    final sameTimeWithCover = _item(
      'z',
      createdAtEpochMs: 10,
      coverArtPath: '/z.jpg',
    );
    expect(
      selectCanonicalMediaItem([sameTimeNoCover, sameTimeWithCover]).id,
      'z',
    );

    final tieB = _item('b', createdAtEpochMs: 10);
    final tieA = _item('a', createdAtEpochMs: 10);
    expect(selectCanonicalMediaItem([tieB, tieA]).id, 'a');
  });
}
