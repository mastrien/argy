import 'package:flutter/material.dart';

import '../../domain/media/media_category.dart';
import '../../domain/media/media_duration_label.dart';
import '../../domain/media/media_item.dart';
import '../media/media_cover_thumbnail.dart';
import '../theme/argy_smooth_palette.dart';
import '../sync/peer_download_offer.dart';
import '../sync/peer_download_scope.dart';

enum MediaItemAction {
  playNext,
  addToQueue,
  editDetails,
  reclassify,
  addToPlaylist,
  delete,
  removeFromPlaylist,
}

const String missingAudioLabel = 'Só no computador';
const String downloadingAudioLabel = 'Baixando do computador';

const Set<MediaItemAction> _needAudio = {
  MediaItemAction.playNext,
  MediaItemAction.addToQueue,
};

class MediaItemTile extends StatelessWidget {
  const MediaItemTile({
    this.onDownloaded,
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

  /// Chamado quando o áudio veio do computador, para a lista reler a faixa.
  final VoidCallback? onDownloaded;

  @override
  Widget build(BuildContext context) {
    final palette = ArgySmoothPalette.of(context);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListTile(
              contentPadding: const EdgeInsetsDirectional.only(
                start: 16,
                end: 8,
              ),
              onTap: item.hasLocalAudio
                  ? onTap
                  : () => offerPeerDownload(
                      context,
                      item,
                      downloader: PeerDownloadScope.maybeOf(context),
                      onDownloaded: onDownloaded,
                    ),
              leading: MediaCoverThumbnail(
                title: item.title,
                category: item.category,
                coverArtPath: item.coverArtPath,
              ),
              title: Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: _MediaItemSubtitle(item: item),
            ),
          ),
          // Preenche toda a borda direita e os cantos do item para evitar que um toque perto de "Mais opções" dispare o play da faixa.
          PopupMenuButton<MediaItemAction>(
            tooltip: 'Ações de ${item.title}',
            onSelected: onAction,
            itemBuilder: (context) => [
              for (final action in actions)
                if (item.hasLocalAudio || !_needAudio.contains(action))
                  PopupMenuItem(value: action, child: Text(_label(action))),
            ],
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 16, end: 20),
              child: Center(
                child: Icon(Icons.more_vert, color: palette.mutedForeground),
              ),
            ),
          ),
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

/// Relê o estado do download para a linha não parecer parada durante ele.
class _MediaItemSubtitle extends StatelessWidget {
  const _MediaItemSubtitle({required this.item});

  final MediaItem item;

  @override
  Widget build(BuildContext context) {
    final downloader = item.hasLocalAudio
        ? null
        : PeerDownloadScope.maybeOf(context);
    return StreamBuilder<void>(
      stream: downloader?.changes,
      builder: (context, _) => Text(
        [
          if (!item.hasLocalAudio)
            downloader?.isDownloading(item.id) ?? false
                ? '$downloadingAudioLabel - '
                : '$missingAudioLabel - ',
          '${item.author} - ',
          formatMediaDurationLabel(item.durationSeconds),
        ].join(),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: ArgySmoothPalette.of(context).mutedForeground),
      ),
    );
  }
}
