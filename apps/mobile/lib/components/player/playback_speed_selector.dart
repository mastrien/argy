import 'package:flutter/material.dart';

import '../../domain/playback/podcast_playback.dart';
import 'playback_controller.dart';

class PlaybackSpeedSelector extends StatelessWidget {
  const PlaybackSpeedSelector({required this.controller, super.key});

  final PlaybackController controller;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      alignment: WrapAlignment.center,
      children: [
        for (final rate in podcastPlaybackRates)
          ChoiceChip(
            label: Text('${_formatRate(rate)}x'),
            selected: controller.podcastRate == rate,
            onSelected: (_) => controller.setPodcastRate(rate),
          ),
      ],
    );
  }

  String _formatRate(double rate) =>
      rate == rate.roundToDouble() ? rate.toInt().toString() : rate.toString();
}
