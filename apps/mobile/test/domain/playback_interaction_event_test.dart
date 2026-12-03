import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/playback/playback_interaction_event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('converte ida e volta todos os tipos de interação', () {
    for (final type in PlaybackInteractionType.values) {
      expect(PlaybackInteractionType.parseStoredValue(type.storedValue), type);
    }
    expect(
      () => PlaybackInteractionType.parseStoredValue('desconhecido'),
      throwsA(isA<ArgyPersistenceError>()),
    );
  });

  test('calcula completionRatio com precisão para skips curtos e longos', () {
    expect(
      computePlaybackCompletionRatio(positionSeconds: 0, durationSeconds: 200),
      0,
    );
    expect(
      computePlaybackCompletionRatio(positionSeconds: -5, durationSeconds: 200),
      0,
    );
    expect(
      computePlaybackCompletionRatio(positionSeconds: 10, durationSeconds: 0),
      0,
    );
    expect(
      computePlaybackCompletionRatio(positionSeconds: 20, durationSeconds: 200),
      closeTo(0.10, 0.0001),
    );
    expect(
      computePlaybackCompletionRatio(
        positionSeconds: 196,
        durationSeconds: 200,
      ),
      closeTo(0.98, 0.0001),
    );
    expect(
      computePlaybackCompletionRatio(
        positionSeconds: 250,
        durationSeconds: 200,
      ),
      1,
    );
  });
}
