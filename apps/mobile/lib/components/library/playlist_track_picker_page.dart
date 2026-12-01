import 'package:flutter/material.dart';

import '../../domain/media/media_category.dart';
import '../../domain/media/media_duration_label.dart';
import '../../domain/media/media_item.dart';
import '../../services/media_library_port.dart';
import '../media/media_cover_thumbnail.dart';
import '../shell/section_empty_state_message.dart';
import '../smoothui/smooth_alert.dart';
import '../smoothui/smooth_animated_tabs.dart';
import '../smoothui/smooth_button.dart';
import 'playlist_track_picker_controller.dart';

const List<SmoothTabItem<MediaCategory?>> _categoryTabs = [
  SmoothTabItem(id: null, label: 'Tudo'),
  SmoothTabItem(id: MediaCategory.music, label: 'Músicas'),
  SmoothTabItem(id: MediaCategory.podcast, label: 'Podcasts'),
];

String describeTracksToAdd(int count) => switch (count) {
  0 => 'Adicionar',
  1 => 'Adicionar 1 faixa',
  _ => 'Adicionar $count faixas',
};

/// Tela de seleção múltipla. Fecha devolvendo os ids escolhidos, na ordem em
/// que foram marcados, ou `null` se o usuário desistir.
class PlaylistTrackPickerPage extends StatefulWidget {
  const PlaylistTrackPickerPage({
    required this.library,
    required this.playlistName,
    required this.idsInPlaylist,
    super.key,
  });

  final MediaLibraryPort library;
  final String playlistName;
  final Set<String> idsInPlaylist;

  @override
  State<PlaylistTrackPickerPage> createState() =>
      _PlaylistTrackPickerPageState();
}

class _PlaylistTrackPickerPageState extends State<PlaylistTrackPickerPage> {
  late final PlaylistTrackPickerController _controller =
      PlaylistTrackPickerController(
        library: widget.library,
        idsInPlaylist: widget.idsInPlaylist,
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
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Adicionar a ${widget.playlistName}')),
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildFilters(),
            Expanded(child: _buildTracks()),
            _buildConfirm(),
          ],
        ),
      ),
    );
  }

  Widget _buildFilters() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            decoration: const InputDecoration(
              hintText: 'Buscar por título ou autor',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: _controller.search,
          ),
          const SizedBox(height: 8),
          SmoothAnimatedTabs<MediaCategory?>(
            items: _categoryTabs,
            activeId: _controller.category,
            onChanged: _controller.filterByCategory,
          ),
          TextButton(
            onPressed: _controller.canToggleVisible
                ? _controller.toggleAllVisible
                : null,
            child: Text(
              _controller.areAllVisibleSelected
                  ? 'Desmarcar todas'
                  : 'Selecionar todas',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTracks() {
    if (_controller.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_controller.errorMessage case final message?) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: SmoothAlert(
          variant: SmoothAlertVariant.destructive,
          title: 'Não foi possível listar a biblioteca',
          description: message,
        ),
      );
    }
    final tracks = _controller.visibleTracks;
    if (tracks.isEmpty) {
      return SectionEmptyStateMessage(
        message: _controller.hasNoTracks
            ? 'Sua biblioteca está vazia.'
            : 'Nenhum resultado para a busca.',
      );
    }
    return ListView.builder(
      itemCount: tracks.length,
      itemBuilder: (context, index) => _buildTrack(tracks[index]),
    );
  }

  Widget _buildTrack(MediaItem item) {
    final isInPlaylist = _controller.isInPlaylist(item);
    final detail = isInPlaylist
        ? 'Já está na playlist'
        : '${item.author} - ${formatMediaDurationLabel(item.durationSeconds)}';
    return CheckboxListTile(
      key: ValueKey('pick-${item.id}'),
      value: isInPlaylist || _controller.isSelected(item),
      onChanged: isInPlaylist ? null : (_) => _controller.toggle(item),
      secondary: MediaCoverThumbnail(
        title: item.title,
        category: item.category,
        coverArtPath: item.coverArtPath,
      ),
      title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
  }

  Widget _buildConfirm() {
    final selected = _controller.selectedIds;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: SmoothButton(
          label: describeTracksToAdd(selected.length),
          onPressed: selected.isEmpty
              ? null
              : () => Navigator.pop(context, selected),
        ),
      ),
    );
  }
}
