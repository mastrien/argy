import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../domain/media/media_category.dart';
import '../../domain/media/media_item.dart';
import '../../domain/media/media_playback_padding.dart';
import '../media/media_cover_thumbnail.dart';
import '../smoothui/smooth_alert.dart';
import '../smoothui/smooth_button.dart';
import '../smoothui/smooth_scrubber.dart';
import '../theme/argy_smooth_palette.dart';
import 'playback_controller.dart';
import 'playback_speed_selector.dart';
import 'queue_sheet.dart';

Future<void> showPlayerSheet(
  BuildContext context,
  PlaybackController controller,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (context) => PlayerSheet(controller: controller),
);

class PlayerSheet extends StatelessWidget {
  const PlayerSheet({required this.controller, super.key});

  final PlaybackController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final track = controller.currentTrack;
        if (track == null) return const SizedBox(height: 120);
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              MediaCoverThumbnail(
                title: track.title,
                category: track.category,
                coverArtPath: track.coverArtPath,
                size: MediaCoverSize.lg,
              ),
              if (controller.errorMessage case final message?) ...[
                const SizedBox(height: 12),
                SmoothAlert(
                  variant: SmoothAlertVariant.destructive,
                  title: 'Não foi possível reproduzir',
                  description: message,
                ),
              ],
              const SizedBox(height: 16),
              _buildTitles(context, track),
              const SizedBox(height: 8),
              SmoothScrubber(
                minSeconds: effectivePlaybackStartSeconds(track).toDouble(),
                currentSeconds: controller.positionSeconds.toDouble(),
                durationSeconds: effectivePlaybackEndSeconds(track).toDouble(),
                onSeek: (seconds) => controller.seekTo(seconds.round()),
              ),
              _buildTransport(track),
              if (track.category == MediaCategory.podcast)
                PlaybackSpeedSelector(controller: controller),
              _buildExtras(context),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTitles(BuildContext context, MediaItem track) {
    final palette = ArgySmoothPalette.of(context);
    return Column(
      children: [
        Text(
          track.title,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        Text(track.author, style: TextStyle(color: palette.mutedForeground)),
      ],
    );
  }

  Widget _buildTransport(MediaItem track) {
    final isPodcast = track.category == MediaCategory.podcast;
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      children: [
        if (isPodcast) _skipButton(-30),
        if (isPodcast) _skipButton(-15),
        SmoothButton(
          icon: LucideIcons.skipBack,
          semanticLabel: 'Faixa anterior',
          size: SmoothButtonSize.icon,
          variant: SmoothButtonVariant.ghost,
          onPressed: controller.queue.canStepBackward
              ? controller.stepPrevious
              : null,
        ),
        SmoothButton(
          icon: controller.isPlaying ? LucideIcons.pause : LucideIcons.play,
          semanticLabel: controller.isPlaying
              ? 'Pausar reprodução'
              : 'Retomar reprodução',
          size: SmoothButtonSize.icon,
          onPressed: controller.togglePlay,
        ),
        SmoothButton(
          icon: LucideIcons.skipForward,
          semanticLabel: 'Próxima faixa',
          size: SmoothButtonSize.icon,
          variant: SmoothButtonVariant.ghost,
          onPressed: controller.queue.canStepForward
              ? controller.stepNext
              : null,
        ),
        if (isPodcast) _skipButton(15),
        if (isPodcast) _skipButton(30),
      ],
    );
  }

  Widget _skipButton(int seconds) => SmoothButton(
    label: seconds > 0 ? '+${seconds}s' : '${seconds}s',
    semanticLabel: seconds > 0
        ? 'Avançar $seconds segundos'
        : 'Voltar ${-seconds} segundos',
    size: SmoothButtonSize.sm,
    variant: SmoothButtonVariant.ghost,
    onPressed: () => controller.skipBy(seconds),
  );

  Widget _buildExtras(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SmoothButton(
          icon: LucideIcons.shuffle,
          semanticLabel: controller.queue.shuffleEnabled
              ? 'Desativar modo aleatório'
              : 'Ativar modo aleatório',
          size: SmoothButtonSize.icon,
          variant: controller.queue.shuffleEnabled
              ? SmoothButtonVariant.candy
              : SmoothButtonVariant.ghost,
          onPressed: () =>
              controller.setShuffle(!controller.queue.shuffleEnabled),
        ),
        SmoothButton(
          icon: LucideIcons.listMusic,
          semanticLabel: 'Fila de reprodução',
          size: SmoothButtonSize.icon,
          variant: SmoothButtonVariant.ghost,
          onPressed: () => showQueueSheet(context, controller),
        ),
      ],
    );
  }
}
