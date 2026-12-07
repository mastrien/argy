import 'package:argy/adapters/audio/just_audio_player.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';

void main() {
  test('isEffectiveAudioPlaying exige play ativo fora de completed e idle', () {
    for (final state in ProcessingState.values) {
      final expectedWhenPlaying = switch (state) {
        ProcessingState.idle || ProcessingState.completed => false,
        ProcessingState.loading ||
        ProcessingState.buffering ||
        ProcessingState.ready => true,
      };
      expect(
        isEffectiveAudioPlaying(PlayerState(true, state)),
        expectedWhenPlaying,
        reason: 'playing=true, state=$state',
      );
      expect(
        isEffectiveAudioPlaying(PlayerState(false, state)),
        isFalse,
        reason: 'playing=false, state=$state',
      );
    }
  });
}
