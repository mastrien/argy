import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../domain/media/media_category.dart';
import '../../domain/playback/mini_player_track.dart';
import '../media/media_cover_thumbnail.dart';
import '../smoothui/smooth_badge.dart';
import '../smoothui/smooth_button.dart';
import '../theme/argy_smooth_palette.dart';

class MiniPlayerDock extends StatelessWidget {
  const MiniPlayerDock({this.track, this.onTogglePlay, this.onOpen, super.key});

  final MiniPlayerTrack? track;
  final VoidCallback? onTogglePlay;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final palette = ArgySmoothPalette.of(context);
    final current = track;
    final isPlaying = current?.isPlaying ?? false;
    return Material(
      color: palette.card,
      shape: Border(top: BorderSide(color: palette.border)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: current == null ? null : onOpen,
                child: Row(
                  children: [
                    MediaCoverThumbnail(
                      title: current?.title ?? 'Argy',
                      category: current?.category ?? MediaCategory.music,
                      coverArtPath: current?.coverArtPath,
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: _buildTitles(palette)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            SmoothButton(
              icon: isPlaying ? LucideIcons.pause : LucideIcons.play,
              semanticLabel: isPlaying
                  ? 'Pausar reprodução'
                  : 'Retomar reprodução',
              size: SmoothButtonSize.icon,
              onPressed: current == null ? null : onTogglePlay,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTitles(ArgySmoothPalette palette) {
    Widget line(String text, Color color, double fontSize) => Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: color, fontSize: fontSize),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        line(
          track?.title ?? 'Nenhum áudio em reprodução',
          palette.foreground,
          13,
        ),
        line(
          track?.author ?? 'Selecione uma música ou podcast',
          palette.mutedForeground,
          12,
        ),
        if (track?.errorMessage case final error?)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: SmoothBadge(
              label: error,
              variant: SmoothBadgeVariant.destructive,
            ),
          )
        else if (track?.badgeLabel case final badge?)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: SmoothBadge(
              label: badge,
              variant: SmoothBadgeVariant.secondary,
            ),
          ),
      ],
    );
  }
}
