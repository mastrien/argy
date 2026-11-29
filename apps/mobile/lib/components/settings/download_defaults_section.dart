import 'package:flutter/material.dart';

import '../../domain/media/audio_output_format.dart';
import 'app_settings_controller.dart';

class DownloadDefaultsSection extends StatefulWidget {
  const DownloadDefaultsSection({required this.controller, super.key});

  final AppSettingsController controller;

  @override
  State<DownloadDefaultsSection> createState() =>
      _DownloadDefaultsSectionState();
}

class _DownloadDefaultsSectionState extends State<DownloadDefaultsSection> {
  late final TextEditingController _directory = TextEditingController(
    text: widget.controller.settings.outputDirectory,
  );

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_syncDirectory);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_syncDirectory);
    _directory.dispose();
    super.dispose();
  }

  void _syncDirectory() {
    final saved = widget.controller.settings.outputDirectory;
    if (_directory.text != saved) _directory.text = saved;
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.controller.settings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Pasta de saída'),
        const SizedBox(height: 8),
        TextField(
          controller: _directory,
          decoration: InputDecoration(
            suffixIcon: IconButton(
              tooltip: 'Salvar pasta de saída',
              icon: const Icon(Icons.check),
              onPressed: () =>
                  widget.controller.saveOutputDirectory(_directory.text),
            ),
          ),
        ),
        const SizedBox(height: 24),
        const Text('Formato padrão'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final format in AudioOutputFormat.values)
              ChoiceChip(
                label: Text(format.name.toUpperCase()),
                selected: settings.defaultAudioFormat == format,
                onSelected: (_) => widget.controller.selectFormat(format),
              ),
          ],
        ),
        const SizedBox(height: 24),
        const Text('Bitrate padrão'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final bitrate in allowedAudioBitratesKbps)
              ChoiceChip(
                label: Text('$bitrate kbps'),
                selected:
                    settings.defaultAudioFormat.supportsBitrateSelection &&
                    settings.defaultBitrateKbps == bitrate,
                onSelected: settings.defaultAudioFormat.supportsBitrateSelection
                    ? (_) => widget.controller.selectBitrate(bitrate)
                    : null,
              ),
          ],
        ),
      ],
    );
  }
}
