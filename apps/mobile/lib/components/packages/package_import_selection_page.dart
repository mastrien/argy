import 'package:flutter/material.dart';

import '../../domain/media/media_duration_label.dart';
import '../../domain/package/package_size_label.dart';
import '../../services/music_package_importer.dart';
import '../smoothui/smooth_button.dart';
import 'package_import_selection_controller.dart';

String describePackageTrackCount(int count) => count == 1
    ? 'O pacote tem 1 faixa. Escolha se ela entra na biblioteca.'
    : 'O pacote tem $count faixas. Escolha o que entra na biblioteca.';

String describeTracksToImport(int count) => switch (count) {
  0 => 'Importar',
  1 => 'Importar 1 faixa',
  _ => 'Importar $count faixas',
};

/// Lista o que há dentro do pacote. Fecha devolvendo os ids escolhidos, ou
/// `null` se o usuário cancelar a operação (a seta de voltar também cancela).
class PackageImportSelectionPage extends StatefulWidget {
  const PackageImportSelectionPage({required this.preview, super.key});

  final PackagePreview preview;

  @override
  State<PackageImportSelectionPage> createState() =>
      _PackageImportSelectionPageState();
}

class _PackageImportSelectionPageState
    extends State<PackageImportSelectionPage> {
  late final PackageImportSelectionController _controller =
      PackageImportSelectionController(widget.preview.tracks);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: const Text('Importar pacote')),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: CustomScrollView(
                slivers: [
                  SliverSafeArea(
                    top: false,
                    bottom: false,
                    sliver: SliverMainAxisGroup(
                      slivers: [
                        SliverToBoxAdapter(child: _buildHeader()),
                        SliverList.builder(
                          itemCount: _controller.tracks.length,
                          itemBuilder: (context, index) =>
                              _buildTrack(_controller.tracks[index]),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            _buildActions(),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final skipped = _controller.alreadyInLibraryCount;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(describePackageTrackCount(_controller.tracks.length)),
          if (skipped > 0)
            Text(
              '$skipped já estão na biblioteca e começam desmarcadas.',
              key: const ValueKey('already-in-library-note'),
            ),
          TextButton(
            onPressed: _controller.toggleAll,
            child: Text(
              _controller.areAllSelected
                  ? 'Desmarcar todas'
                  : 'Selecionar todas',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTrack(PackageTrackPreview entry) {
    final track = entry.track;
    final details = [
      track.author,
      formatMediaDurationLabel(track.durationSeconds),
      formatPackageSizeLabel(entry.audioBytes),
      if (entry.alreadyInLibrary) 'Já na biblioteca',
    ].where((part) => part.isNotEmpty).join(' - ');
    return CheckboxListTile(
      key: ValueKey('import-${track.id}'),
      value: _controller.isSelected(entry),
      onChanged: (_) => _controller.toggle(entry),
      title: Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(details, maxLines: 2, overflow: TextOverflow.ellipsis),
    );
  }

  Widget _buildActions() {
    final count = _controller.selectedCount;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (count > 0)
              Text(
                'Ocupa ${formatPackageSizeLabel(_controller.selectedBytes)}',
                key: const ValueKey('selected-size'),
                textAlign: TextAlign.center,
              ),
            SmoothButton(
              label: describeTracksToImport(count),
              onPressed: count == 0
                  ? null
                  : () => Navigator.pop(context, _controller.selectedIds),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar importação'),
            ),
          ],
        ),
      ),
    );
  }
}
