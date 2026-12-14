import 'package:flutter/material.dart';

import '../../domain/media/media_category.dart';
import '../../domain/media/media_item.dart';
import '../../domain/media/media_metadata_edit.dart';
import '../../domain/media/playlist_summary.dart';
import '../../domain/playback/playback_queue_engine.dart';
import '../../services/media_library_port.dart';
import '../../services/media_metadata_editor.dart';
import '../../services/playlist_library_port.dart';
import '../player/playback_controller.dart';
import '../shell/section_empty_state_message.dart';
import '../sync/peer_download_reload.dart';
import '../smoothui/smooth_alert.dart';
import 'media_item_tile.dart';
import 'media_library_controller.dart';
import 'media_metadata_dialog.dart';

class MediaLibrarySection extends StatefulWidget {
  const MediaLibrarySection({
    required this.category,
    required this.library,
    required this.playlists,
    required this.playback,
    required this.metadata,
    super.key,
  });

  final MediaCategory category;
  final MediaLibraryPort library;
  final PlaylistLibraryPort playlists;
  final PlaybackController playback;
  final MediaMetadataEditor metadata;

  @override
  State<MediaLibrarySection> createState() => _MediaLibrarySectionState();
}

class _MediaLibrarySectionState extends State<MediaLibrarySection> {
  late final MediaLibraryController _controller = MediaLibraryController(
    category: widget.category,
    library: widget.library,
    playlists: widget.playlists,
    editor: widget.metadata,
  );

  @override
  void initState() {
    super.initState();
    _controller.load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      PeerDownloadReload(onCompleted: _controller.load, child: _buildContent());

  Widget _buildContent() {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              decoration: InputDecoration(
                hintText:
                    'Buscar por título ou '
                    '${authorFieldLabel(widget.category).toLowerCase()}',
                prefixIcon: const Icon(Icons.search),
              ),
              onChanged: _controller.search,
            ),
          ),
          if (_controller.errorMessage case final message?)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: SmoothAlert(
                variant: SmoothAlertVariant.destructive,
                title: 'Operação não concluída',
                description: message,
              ),
            ),
          Expanded(child: _buildList()),
        ],
      ),
    );
  }

  Widget _buildList() {
    if (_controller.items.isEmpty) {
      return SectionEmptyStateMessage(
        message: _controller.searchQuery.trim().isEmpty
            ? 'Nenhum item nesta biblioteca ainda.'
            : 'Nenhum resultado para a busca.',
      );
    }
    return ListView.builder(
      itemCount: _controller.items.length,
      itemBuilder: (context, index) {
        final item = _controller.items[index];
        return MediaItemTile(
          item: item,
          onTap: () => widget.playback.playTracks(
            _controller.items,
            startTrackId: item.id,
          ),
          actions: const [
            MediaItemAction.playNext,
            MediaItemAction.addToQueue,
            MediaItemAction.editDetails,
            MediaItemAction.reclassify,
            MediaItemAction.addToPlaylist,
            MediaItemAction.delete,
          ],
          onAction: (action) => _handleAction(item, action),
        );
      },
    );
  }

  Future<void> _handleAction(MediaItem item, MediaItemAction action) async {
    switch (action) {
      case MediaItemAction.playNext:
        await widget.playback.enqueue(item, QueuePlacement.next);
      case MediaItemAction.addToQueue:
        await widget.playback.enqueue(item, QueuePlacement.end);
      case MediaItemAction.editDetails:
        await _editDetails(item);
      case MediaItemAction.reclassify:
        final target = item.category == MediaCategory.music
            ? MediaCategory.podcast
            : MediaCategory.music;
        await _controller.reclassify(item, target);
      case MediaItemAction.delete:
        await _controller.delete(item);
      case MediaItemAction.addToPlaylist:
        await _pickPlaylistAndAdd(item);
      case MediaItemAction.removeFromPlaylist:
        break;
    }
  }

  Future<void> _editDetails(MediaItem item) {
    final playback = widget.playback;
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => MediaMetadataDialog(
        item: item,
        onSave: (edit) async =>
            playback.refreshTrack(await _controller.editMetadata(item, edit)),
      ),
    );
  }

  Future<void> _pickPlaylistAndAdd(MediaItem item) async {
    final available = await _controller.listPlaylists();
    if (!mounted) return;
    final chosen = await showDialog<PlaylistSummary>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Adicionar à playlist'),
        children: available.isEmpty
            ? [
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('Crie uma playlist na aba Playlists primeiro.'),
                ),
              ]
            : [
                for (final playlist in available)
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, playlist),
                    child: Text(playlist.name),
                  ),
              ],
      ),
    );
    if (chosen == null) return;
    await _controller.addToPlaylist(item, chosen.id);
  }
}
