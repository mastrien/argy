import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../services/app_settings_port.dart';
import '../../services/media_library_port.dart';
import '../../services/music_package_services.dart';
import '../library/playlist_track_picker_page.dart';
import '../smoothui/smooth_alert.dart';
import 'music_packages_controller.dart';
import 'package_import_selection_page.dart';

String describeTracksToExport(int count) => switch (count) {
  0 => 'Exportar',
  1 => 'Exportar 1 faixa',
  _ => 'Exportar $count faixas',
};

class MusicPackagesScreen extends StatefulWidget {
  const MusicPackagesScreen({
    required this.packages,
    required this.library,
    required this.settings,
    super.key,
  });

  final MusicPackageServices packages;
  final MediaLibraryPort library;
  final AppSettingsPort settings;

  @override
  State<MusicPackagesScreen> createState() => _MusicPackagesScreenState();
}

class _MusicPackagesScreenState extends State<MusicPackagesScreen> {
  late final MusicPackagesController _controller = MusicPackagesController(
    packages: widget.packages,
    library: widget.library,
    settings: widget.settings,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) => PopScope(
        // Sair no meio deixaria a operação rodando sem ninguém para cancelar.
        canPop: !_controller.isBusy,
        child: Scaffold(
          appBar: AppBar(title: const Text('Pacotes de música')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Um pacote é um arquivo .zip com músicas e capas. Use para '
                'levar sua biblioteca para outro aparelho.',
              ),
              const SizedBox(height: 16),
              if (_controller.isBusy) _buildBusy(),
              if (_controller.outcome case final outcome?)
                _buildOutcome(outcome),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(LucideIcons.packageOpen),
                title: const Text('Exportar músicas'),
                subtitle: const Text('Escolher faixas e criar um pacote'),
                enabled: !_controller.isBusy,
                onTap: _export,
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(LucideIcons.packagePlus),
                title: const Text('Importar pacote'),
                subtitle: const Text('Escolher um .zip e decidir o que entra'),
                enabled: !_controller.isBusy,
                onTap: _import,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _export() async {
    final chosen = await Navigator.push<List<String>>(
      context,
      MaterialPageRoute(
        builder: (context) => PlaylistTrackPickerPage(
          library: widget.library,
          title: 'Exportar músicas',
          onlyWithAudio: true,
          confirmLabelFor: describeTracksToExport,
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    await _controller.exportTracks(chosen);
  }

  Future<void> _import() async {
    final preview = await _controller.openPackageForImport();
    if (preview == null) return;
    if (!mounted) {
      await _controller.discardPreview(preview);
      return;
    }
    final chosen = await Navigator.push<Set<String>>(
      context,
      MaterialPageRoute(
        builder: (context) => PackageImportSelectionPage(preview: preview),
      ),
    );
    if (chosen == null || !mounted) {
      await _controller.discardPreview(preview);
      return;
    }
    await _controller.importTracks(preview, chosen);
  }

  Widget _buildBusy() {
    final progress = _controller.progress;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_controller.busyLabel ?? ''),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            key: const ValueKey('packages-progress'),
            value: progress == null || progress.total == 0
                ? null
                : progress.done / progress.total,
          ),
          if (progress != null) Text('${progress.done} de ${progress.total}'),
          if (_controller.canCancel)
            TextButton(
              onPressed: _controller.cancel,
              child: const Text('Cancelar'),
            ),
        ],
      ),
    );
  }

  Widget _buildOutcome(PackagesOutcome outcome) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: SmoothAlert(
        variant: switch (outcome.kind) {
          PackagesOutcomeKind.success => SmoothAlertVariant.success,
          PackagesOutcomeKind.warning => SmoothAlertVariant.warning,
          PackagesOutcomeKind.error => SmoothAlertVariant.destructive,
        },
        title: outcome.title,
        description: outcome.lines.join('\n'),
        action: TextButton(
          onPressed: _controller.dismissOutcome,
          child: const Text('Fechar'),
        ),
      ),
    );
  }
}
