import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:argy/domain/playback/podcast_playback.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/in_memory_library_ports.dart';

MediaItem _item({
  required MediaCategory category,
  required int duration,
  required int lastPosition,
}) {
  final base = sampleMediaItem(
    'x',
    durationSeconds: duration,
    category: category,
  );
  return MediaItem(
    id: base.id,
    title: base.title,
    author: base.author,
    sourceUrl: base.sourceUrl,
    sourceProvider: base.sourceProvider,
    durationSeconds: duration,
    category: category,
    isCategoryManual: false,
    audioFormat: base.audioFormat,
    bitrateKbps: base.bitrateKbps,
    filePath: base.filePath,
    lastPositionSeconds: lastPosition,
    createdAtEpochMs: 1,
  );
}

void main() {
  group('retomada', () {
    test('podcast retoma da posição salva', () {
      expect(
        resolveInitialResumeSeconds(
          _item(
            category: MediaCategory.podcast,
            duration: 3000,
            lastPosition: 745,
          ),
        ),
        745,
      );
    });

    test('podcast concluído (posição >= duração) reinicia do zero', () {
      for (final saved in [3000, 3001, 99999]) {
        expect(
          resolveInitialResumeSeconds(
            _item(
              category: MediaCategory.podcast,
              duration: 3000,
              lastPosition: saved,
            ),
          ),
          0,
          reason: '$saved',
        );
      }
      expect(
        resolveInitialResumeSeconds(
          _item(
            category: MediaCategory.podcast,
            duration: 3000,
            lastPosition: 2999,
          ),
        ),
        2999,
      );
    });

    test('duração desconhecida (0) mantém a posição; negativa vira 0', () {
      expect(
        resolveInitialResumeSeconds(
          _item(category: MediaCategory.podcast, duration: 0, lastPosition: 50),
        ),
        50,
      );
      expect(
        resolveInitialResumeSeconds(
          _item(
            category: MediaCategory.podcast,
            duration: 100,
            lastPosition: -5,
          ),
        ),
        0,
      );
    });

    test('música nunca retoma', () {
      expect(
        resolveInitialResumeSeconds(
          _item(
            category: MediaCategory.music,
            duration: 200,
            lastPosition: 120,
          ),
        ),
        0,
      );
    });
  });

  group('saltos e clamp', () {
    test('saltos de 15 e 30 s ficam entre 0 e a duração', () {
      expect(playbackSkipSeconds, [-30, -15, 15, 30]);
      expect(computeSkippedPositionSeconds(100, 30, 1000), 130);
      expect(computeSkippedPositionSeconds(100, -15, 1000), 85);
      expect(computeSkippedPositionSeconds(10, -30, 1000), 0);
      expect(computeSkippedPositionSeconds(990, 30, 1000), 1000);
    });

    test('sem duração conhecida só aplica o piso de zero', () {
      expect(computeSkippedPositionSeconds(10, 30, 0), 40);
      expect(computeSkippedPositionSeconds(10, -30, 0), 0);
    });

    test('clampPlaybackPositionSeconds', () {
      expect(clampPlaybackPositionSeconds(500, 1800), 500);
      expect(clampPlaybackPositionSeconds(2400, 1800), 1800);
      expect(clampPlaybackPositionSeconds(-3, 1800), 0);
      expect(clampPlaybackPositionSeconds(120, 0), 120);
    });
  });

  group('velocidade', () {
    test('só as cinco velocidades de podcast são aceitas', () {
      expect(podcastPlaybackRates, [1, 1.25, 1.5, 1.75, 2]);
      for (final rate in podcastPlaybackRates) {
        expect(isSupportedPodcastPlaybackRate(rate), isTrue);
      }
      for (final rate in [0.5, 1.1, 2.5, 0.0]) {
        expect(isSupportedPodcastPlaybackRate(rate), isFalse);
      }
    });

    test('música mantém 1x; podcast usa a escolhida', () {
      expect(playbackRateFor(MediaCategory.music, 2), 1);
      expect(playbackRateFor(MediaCategory.podcast, 1.5), 1.5);
    });
  });
}
