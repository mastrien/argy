import 'package:flutter/material.dart';

import '../../domain/media/media_item.dart';
import '../../domain/media/playlist_summary.dart';
import '../../domain/playback/playback_queue_engine.dart';
import '../../services/media_library_port.dart';
import '../../services/playlist_library_port.dart';
import '../media/media_cover_thumbnail.dart';
import '../media/playlist_cover_mosaic.dart';
import '../player/playback_controller.dart';
import '../shell/section_empty_state_message.dart';
import '../smoothui/smooth_alert.dart';
import '../smoothui/smooth_button.dart';
import '../sync/peer_download_reload.dart';
import 'media_item_tile.dart';
import 'playlist_delete_confirmation_dialog.dart';
import 'playlist_track_picker_page.dart';
import 'playlists_controller.dart';

class PlaylistsSection extends StatefulWidget {
  const PlaylistsSection({
    required this.playlists,
    required this.library,
    required this.playback,
    super.key,
  });

  final PlaylistLibraryPort playlists;
  final MediaLibraryPort library;
  final PlaybackController playback;

  @override
  State<PlaylistsSection> createState() => _PlaylistsSectionState();
}

class _PlaylistsSectionState extends State<PlaylistsSection> {
  late final PlaylistsController _controller = PlaylistsController(
    widget.playlists,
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
  Widget build(BuildContext context) => PeerDownloadReload(
    onCompleted: _controller.reload,
    child: _buildContent(),
  );

  Widget _buildContent() {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_controller.errorMessage case final message?)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: SmoothAlert(
                variant: SmoothAlertVariant.destructive,
                title: 'Operação não concluída',
                description: message,
              ),
            ),
          Expanded(
            child: _controller.opened == null
                ? _buildSummaries()
                : _buildOpenedPlaylist(_controller.opened!),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaries() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: TextButton.icon(
              onPressed: _promptNewPlaylist,
              icon: const Icon(Icons.add),
              label: const Text('Nova playlist'),
            ),
          ),
        ),
        Expanded(
          child: _controller.summaries.isEmpty
              ? const SectionEmptyStateMessage(
                  message: 'Nenhuma playlist criada ainda.',
                )
              : ListView(
                  children: [
                    for (final playlist in _controller.summaries)
                      ListTile(
                        leading: PlaylistCoverMosaic(
                          name: playlist.name,
                          covers: playlist.previewCovers,
                          size: MediaCoverSize.md,
                        ),
                        title: Text(playlist.name),
                        subtitle: Text('${playlist.trackCount} faixas'),
                        onTap: () => _controller.open(playlist),
                        trailing: IconButton(
                          tooltip: 'Excluir ${playlist.name}',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _confirmAndDelete(playlist),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildOpenedPlaylist(PlaylistSummary playlist) {
    final tracks = _controller.openedTracks;
    final covers = [
      for (final track in tracks.take(4))
        PlaylistCoverTile(
          category: track.category,
          coverArtPath: track.coverArtPath,
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 16, 4),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Voltar às playlists',
                icon: const Icon(Icons.arrow_back),
                onPressed: _controller.close,
              ),
              PlaylistCoverMosaic(
                name: playlist.name,
                covers: covers,
                size: MediaCoverSize.md,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      playlist.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      '${tracks.length} faixas',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(child: _buildOpenedTracks(playlist)),
      ],
    );
  }

  // O botão rola com as faixas: fixo, tomaria a altura delas em tela baixa.
  Widget _buildOpenedTracks(PlaylistSummary playlist) {
    final tracks = _controller.openedTracks;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: SmoothButton(
              label: 'Adicionar músicas',
              icon: Icons.playlist_add,
              isLoading: _controller.isAddingTracks,
              onPressed: () => _pickTracks(playlist),
            ),
          ),
        ),
        if (tracks.isEmpty)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: SectionEmptyStateMessage(
              message: 'Esta playlist ainda não tem faixas.',
            ),
          )
        else
          SliverList.builder(
            itemCount: tracks.length,
            itemBuilder: (context, index) =>
                _buildOpenedTrack(playlist, tracks[index]),
          ),
      ],
    );
  }

  Widget _buildOpenedTrack(PlaylistSummary playlist, MediaItem track) {
    return MediaItemTile(
      item: track,
      onTap: () => widget.playback.playTracks(
        _controller.openedTracks,
        startTrackId: track.id,
        playlistId: playlist.id,
        playlistName: playlist.name,
      ),
      actions: const [
        MediaItemAction.playNext,
        MediaItemAction.addToQueue,
        MediaItemAction.removeFromPlaylist,
      ],
      onAction: (action) => _handleTrackAction(track, action),
    );
  }

  Future<void> _handleTrackAction(
    MediaItem track,
    MediaItemAction action,
  ) async {
    switch (action) {
      case MediaItemAction.playNext:
        await widget.playback.enqueue(track, QueuePlacement.next);
      case MediaItemAction.addToQueue:
        await widget.playback.enqueue(track, QueuePlacement.end);
      case MediaItemAction.removeFromPlaylist:
        await _controller.removeTrack(track);
      case MediaItemAction.editDetails:
      case MediaItemAction.reclassify:
      case MediaItemAction.addToPlaylist:
      case MediaItemAction.delete:
        break;
    }
  }

  Future<void> _pickTracks(PlaylistSummary playlist) async {
    final chosen = await Navigator.push<List<String>>(
      context,
      MaterialPageRoute(
        builder: (context) => PlaylistTrackPickerPage(
          library: widget.library,
          title: 'Adicionar a ${playlist.name}',
          confirmLabelFor: describeTracksToAdd,
          idsInPlaylist: {
            for (final track in _controller.openedTracks) track.id,
          },
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    await _controller.addTracks(playlist.id, chosen);
  }

  Future<void> _confirmAndDelete(PlaylistSummary playlist) async {
    final confirmed = await confirmPlaylistDeletion(context, playlist);
    if (!confirmed || !mounted) return;
    await _controller.delete(playlist);
  }

  Future<void> _promptNewPlaylist() async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => const _NewPlaylistDialog(),
    );
    if (name == null) return;
    await _controller.create(name);
  }
}

class _NewPlaylistDialog extends StatefulWidget {
  const _NewPlaylistDialog();

  @override
  State<_NewPlaylistDialog> createState() => _NewPlaylistDialogState();
}

class _NewPlaylistDialogState extends State<_NewPlaylistDialog> {
  final TextEditingController _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nova playlist'),
      content: TextField(
        controller: _name,
        autofocus: true,
        decoration: const InputDecoration(hintText: 'Nome da playlist'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _name.text),
          child: const Text('Criar'),
        ),
      ],
    );
  }
}
