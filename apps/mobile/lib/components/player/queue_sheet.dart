import 'package:flutter/material.dart';

import '../../domain/media/media_item.dart';
import '../media/media_cover_thumbnail.dart';
import '../theme/argy_smooth_palette.dart';
import 'playback_controller.dart';

Future<void> showQueueSheet(
  BuildContext context,
  PlaybackController controller,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (context) => QueueSheet(controller: controller),
);

class QueueSheet extends StatelessWidget {
  const QueueSheet({required this.controller, super.key});

  final PlaybackController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final queue = controller.queue;
        final palette = ArgySmoothPalette.of(context);
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.7,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildHeader(palette),
              if (queue.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('A fila está vazia.'),
                )
              else
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final track in queue.orderedTracks)
                        _buildTrack(track, palette),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHeader(ArgySmoothPalette palette) {
    final queue = controller.queue;
    final source = queue.activePlaylistName;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          source == null
              ? 'Fila de reprodução'
              : 'Fila de reprodução - $source',
          style: TextStyle(
            color: palette.foreground,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildTrack(MediaItem track, ArgySmoothPalette palette) {
    final isCurrent = controller.currentTrack?.id == track.id;
    return ListTile(
      selected: isCurrent,
      leading: MediaCoverThumbnail(
        title: track.title,
        category: track.category,
        coverArtPath: track.coverArtPath,
        size: MediaCoverSize.sm,
      ),
      title: Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        isCurrent ? 'Tocando agora' : track.author,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () => controller.selectFromQueue(track),
      trailing: IconButton(
        tooltip: 'Remover ${track.title} da fila',
        icon: const Icon(Icons.close),
        onPressed: () => controller.removeFromQueue(track),
      ),
    );
  }
}
