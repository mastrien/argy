import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/media/media_playback_padding.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/in_memory_library_ports.dart';

void main() {
  test(
    'faz parse de segundos, mm:ss e h:mm:ss e rejeita formatos invalidos',
    () {
      expect(parsePlaybackTimestampSeconds(''), isNull);
      expect(parsePlaybackTimestampSeconds('   '), isNull);
      expect(parsePlaybackTimestampSeconds('0'), 0);
      expect(parsePlaybackTimestampSeconds('10'), 10);
      expect(parsePlaybackTimestampSeconds('0:10'), 10);
      expect(parsePlaybackTimestampSeconds('3:22'), 202);
      expect(parsePlaybackTimestampSeconds('1:02:03'), 3723);

      for (final invalid in ['-5', '3:60', '3:5', 'abc', '1:2:3:4', '0:1:2']) {
        expect(
          () => parsePlaybackTimestampSeconds(invalid),
          throwsA(isA<ArgyInvalidInputError>()),
          reason: invalid,
        );
      }
    },
  );

  test('formata e valida limites de inicio e fim em relacao a duracao', () {
    expect(formatPlaybackPaddingField(null), '');
    expect(formatPlaybackPaddingField(10), '0:10');
    expect(formatPlaybackPaddingField(202), '3:22');

    final normalized = validateMediaPlaybackPadding(
      startSeconds: 10,
      endSeconds: 200,
      durationSeconds: 200,
    );
    expect((normalized.startSeconds, normalized.endSeconds), (10, null));

    expect(
      () => validateMediaPlaybackPadding(
        startSeconds: -1,
        endSeconds: null,
        durationSeconds: 200,
      ),
      throwsA(isA<ArgyInvalidInputError>()),
    );
    expect(
      () => validateMediaPlaybackPadding(
        startSeconds: 200,
        endSeconds: null,
        durationSeconds: 200,
      ),
      throwsA(isA<ArgyInvalidInputError>()),
    );
    expect(
      () => validateMediaPlaybackPadding(
        startSeconds: 30,
        endSeconds: 30,
        durationSeconds: 200,
      ),
      throwsA(isA<ArgyInvalidInputError>()),
    );
    expect(
      () => validateMediaPlaybackPadding(
        startSeconds: 10,
        endSeconds: 205,
        durationSeconds: 200,
      ),
      throwsA(isA<ArgyInvalidInputError>()),
    );
  });

  test('calcula janela efetiva, clamp e ajuste ao vivo com seguranca', () {
    final item = sampleMediaItem(
      'm1',
      durationSeconds: 220,
      playbackStartSeconds: 10,
      playbackEndSeconds: 202,
    );
    expect(effectivePlaybackStartSeconds(item), 10);
    expect(effectivePlaybackEndSeconds(item), 202);
    expect(hasCustomPlaybackEnd(item), isTrue);
    expect(clampTrackPlaybackPositionSeconds(item, 4), 10);
    expect(clampTrackPlaybackPositionSeconds(item, 215), 202);
    expect(clampTrackPlaybackPositionSeconds(item, 120), 120);

    final corrupted = sampleMediaItem(
      'm2',
      durationSeconds: 100,
      playbackStartSeconds: 150,
      playbackEndSeconds: 250,
    );
    expect(effectivePlaybackStartSeconds(corrupted), 0);
    expect(effectivePlaybackEndSeconds(corrupted), 100);
    expect(hasCustomPlaybackEnd(corrupted), isFalse);

    expect(
      resolveLivePaddingAdjustment(
        track: item,
        currentPositionSeconds: 5,
        isPlaying: true,
      ),
      (action: TrackPaddingAction.seekToStart, positionSeconds: 10),
    );
    expect(
      resolveLivePaddingAdjustment(
        track: item,
        currentPositionSeconds: 202,
        isPlaying: true,
      ),
      (action: TrackPaddingAction.completeAtEnd, positionSeconds: 202),
    );
    expect(
      resolveLivePaddingAdjustment(
        track: item,
        currentPositionSeconds: 210,
        isPlaying: false,
      ),
      (action: TrackPaddingAction.seekToEnd, positionSeconds: 202),
    );
    expect(
      resolveLivePaddingAdjustment(
        track: item,
        currentPositionSeconds: 100,
        isPlaying: true,
      ),
      (action: TrackPaddingAction.none, positionSeconds: 100),
    );
  });
}
