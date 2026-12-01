import 'package:flutter/material.dart';

import '../../domain/media/media_category.dart';
import '../../domain/media/media_duration_label.dart';
import '../../domain/media/media_item.dart';
import '../media/media_cover_thumbnail.dart';
import '../theme/argy_smooth_palette.dart';

enum MediaItemAction {
  playNext,
  addToQueue,
  editDetails,
  reclassify,
  addToPlaylist,
  delete,
  removeFromPlaylist,
}

class MediaItemTile extends StatelessWidget {
  const MediaItemTile({
    required this.item,
    required this.actions,
    required this.onAction,
    this.onTap,
    super.key,
  });

  final MediaItem item;
  final List<MediaItemAction> actions;
  final ValueChanged<MediaItemAction> onAction;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = ArgySmoothPalette.of(context);
    return ListTile(
      onTap: onTap,
      leading: MediaCoverThumbnail(
        title: item.title,
        category: item.category,
        coverArtPath: item.coverArtPath,
      ),
      title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '${item.author} - ${formatMediaDurationLabel(item.durationSeconds)}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: palette.mutedForeground),
      ),
      trailing: PopupMenuButton<MediaItemAction>(
        tooltip: 'Ações de ${item.title}',
        onSelected: onAction,
        itemBuilder: (context) => [
          for (final action in actions)
            PopupMenuItem(value: action, child: Text(_label(action))),
        ],
      ),
    );
  }

  String _label(MediaItemAction action) => switch (action) {
    MediaItemAction.playNext => 'Tocar em seguida',
    MediaItemAction.addToQueue => 'Adicionar ao fim da fila',
    MediaItemAction.editDetails => 'Editar informações',
    MediaItemAction.reclassify =>
      item.category == MediaCategory.music
          ? 'Mover para Podcasts'
          : 'Mover para Músicas',
    MediaItemAction.addToPlaylist => 'Adicionar à playlist',
    MediaItemAction.delete => 'Excluir',
    MediaItemAction.removeFromPlaylist => 'Remover da playlist',
  };
}
