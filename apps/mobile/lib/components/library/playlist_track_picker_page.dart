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

/// Altura útil abaixo da qual o botão de confirmar sobe para a barra do topo.
const double compactPickerHeight = 480;

String describeTracksToAdd(int count) => switch (count) {
  0 => 'Adicionar',
  1 => 'Adicionar 1 faixa',
  _ => 'Adicionar $count faixas',
};

/// Tela de seleção múltipla. Fecha devolvendo os ids escolhidos, na ordem em
/// que foram marcados, ou `null` se o usuário desistir. Serve às playlists e
/// à exportação de pacotes: o que muda é o título e o rótulo de confirmar.
class PlaylistTrackPickerPage extends StatefulWidget {
  const PlaylistTrackPickerPage({
    required this.library,
    required this.title,
    required this.confirmLabelFor,
    this.idsInPlaylist = const {},
    this.onlyWithAudio = false,
    super.key,
  });

  final MediaLibraryPort library;
  final String title;
  final String Function(int count) confirmLabelFor;
  final Set<String> idsInPlaylist;

  /// Para exportar: sem o arquivo aqui não há o que pôr no pacote.
  final bool onlyWithAudio;

  @override
  State<PlaylistTrackPickerPage> createState() =>
      _PlaylistTrackPickerPageState();
}

class _PlaylistTrackPickerPageState extends State<PlaylistTrackPickerPage> {
  late final PlaylistTrackPickerController _controller =
      PlaylistTrackPickerController(
        library: widget.library,
        idsInPlaylist: widget.idsInPlaylist,
        onlyWithAudio: widget.onlyWithAudio,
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
    final isCompact = _isShortScreen(MediaQuery.of(context));
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: Text(widget.title),
          actions: [if (isCompact) _buildCompactConfirm()],
        ),
        // Os filtros rolam com a lista: fixos, não sobraria altura para ela.
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: CustomScrollView(
                slivers: [
                  // Sem o botão embaixo, é a lista que respeita a folga do
                  // sistema; nas laterais, os filtros sempre.
                  SliverSafeArea(
                    top: false,
                    bottom: isCompact,
                    sliver: SliverMainAxisGroup(
                      slivers: [
                        SliverToBoxAdapter(child: _buildFilters()),
                        _buildTracks(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (!isCompact) _buildConfirm(),
          ],
        ),
      ),
    );
  }

  bool _isShortScreen(MediaQueryData media) =>
      media.size.height - media.viewInsets.bottom - media.padding.top <
      compactPickerHeight;

  VoidCallback? get _confirm {
    final selected = _controller.selectedIds;
    return selected.isEmpty ? null : () => Navigator.pop(context, selected);
  }

  // Um ícone cabe em qualquer largura e tamanho de fonte.
  Widget _buildCompactConfirm() {
    final count = _controller.selectedIds.length;
    return IconButton(
      tooltip: widget.confirmLabelFor(count),
      onPressed: _confirm,
      icon: Badge(
        isLabelVisible: count > 0,
        label: Text('$count'),
        child: const Icon(Icons.check),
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
              hintText: 'Buscar por título, autor ou coleção',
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
      return _fillRemaining(const Center(child: CircularProgressIndicator()));
    }
    if (_controller.errorMessage case final message?) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: SmoothAlert(
            variant: SmoothAlertVariant.destructive,
            title: 'Não foi possível listar a biblioteca',
            description: message,
          ),
        ),
      );
    }
    final tracks = _controller.visibleTracks;
    if (tracks.isEmpty) {
      return _fillRemaining(
        SectionEmptyStateMessage(
          message: _controller.hasNoTracks
              ? 'Sua biblioteca está vazia.'
              : 'Nenhum resultado para a busca.',
        ),
      );
    }
    return SliverList.builder(
      itemCount: tracks.length,
      itemBuilder: (context, index) => _buildTrack(tracks[index]),
    );
  }

  Widget _fillRemaining(Widget child) =>
      SliverFillRemaining(hasScrollBody: false, child: child);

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
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: SmoothButton(
          label: widget.confirmLabelFor(_controller.selectedIds.length),
          onPressed: _confirm,
        ),
      ),
    );
  }
}
