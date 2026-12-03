import '../domain/playback/playback_interaction_event.dart';

/// Estrutura de coleta para histórico de interações de reprodução; o motor de
/// recomendação consumirá estes eventos no futuro.
abstract interface class PlaybackInteractionPort {
  Future<void> recordEvent(PlaybackInteractionEvent event);

  Future<List<PlaybackInteractionEvent>> listEvents({
    int? sinceEpochMs,
    int? limit,
  });

  Future<int> countEvents();
}
