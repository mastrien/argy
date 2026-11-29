import 'package:argy/components/player/playback_controller.dart';
import 'package:argy/services/playback_position_saver.dart';

import 'fake_audio_player.dart';
import 'in_memory_library_ports.dart';

typedef PlayerRig = ({PlaybackController controller, FakeAudioPlayer player});

PlayerRig buildTestPlayback(InMemoryMediaLibrary library) {
  final player = FakeAudioPlayer();
  final controller = PlaybackController(
    player: player,
    saver: PlaybackPositionSaver(library),
    random: () => 0.5,
  );
  return (controller: controller, player: player);
}
