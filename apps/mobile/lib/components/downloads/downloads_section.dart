import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../services/download_queue.dart';
import '../shell/section_empty_state_message.dart';
import '../smoothui/smooth_alert.dart';
import '../smoothui/smooth_button.dart';
import 'download_job_card.dart';
import 'failed_link_card.dart';
import 'downloads_controller.dart';
import 'peer_transfers_builder.dart';
import 'probing_link_card.dart';

class DownloadsSection extends StatefulWidget {
  const DownloadsSection({required this.queue, super.key});

  final DownloadQueue queue;

  @override
  State<DownloadsSection> createState() => _DownloadsSectionState();
}

class _DownloadsSectionState extends State<DownloadsSection> {
  late final DownloadsController _controller = DownloadsController(
    widget.queue,
  );
  final TextEditingController _url = TextEditingController();

  @override
  void initState() {
    super.initState();
    _controller.refresh();
  }

  @override
  void dispose() {
    _controller.dispose();
    _url.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildUrlField(),
          if (_controller.errorMessage case final message?)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: SmoothAlert(
                variant: SmoothAlertVariant.destructive,
                title: 'Não foi possível concluir',
                description: message,
              ),
            ),
          Expanded(child: _buildJobs()),
        ],
      ),
    );
  }

  Widget _buildUrlField() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _url,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(
              hintText: 'Link do YouTube ou do Google Drive',
              suffixIcon: IconButton(
                tooltip: 'Adicionar à fila',
                icon: const Icon(Icons.download),
                onPressed: _controller.isEnqueuing ? null : _submit,
              ),
            ),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 8),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _url,
            builder: (context, value, _) => Row(
              children: [
                Expanded(
                  child: SmoothButton(
                    label: 'Colar',
                    icon: LucideIcons.clipboardPaste,
                    variant: SmoothButtonVariant.outline,
                    size: SmoothButtonSize.sm,
                    onPressed: _controller.isEnqueuing
                        ? null
                        : _pasteFromClipboard,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SmoothButton(
                    label: 'Limpar',
                    icon: LucideIcons.eraser,
                    variant: SmoothButtonVariant.outline,
                    size: SmoothButtonSize.sm,
                    onPressed: value.text.isEmpty || _controller.isEnqueuing
                        ? null
                        : _url.clear,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildJobs() => PeerTransfersBuilder(
    builder: (context, running, finished) => _buildJobList(running, finished),
  );

  Widget _buildJobList(List<Widget> peerRunning, List<Widget> peerFinished) {
    final hasNothingToShow =
        peerRunning.isEmpty &&
        peerFinished.isEmpty &&
        _controller.jobs.isEmpty &&
        _controller.probingLinks.isEmpty &&
        _controller.failedLinks.isEmpty;
    if (hasNothingToShow) {
      return const SectionEmptyStateMessage(
        message: 'Nenhum download ainda. Cole um link acima para começar.',
      );
    }
    return ListView(
      children: [
        ...peerRunning,
        for (final link in _controller.probingLinks) ProbingLinkCard(url: link),
        for (final failure in _controller.failedLinks)
          FailedLinkCard(
            key: ValueKey('failed-${failure.url}'),
            failure: failure,
            onRetry: _controller.isEnqueuing
                ? null
                : () => _controller.addUrl(failure.url),
            onDismiss: () => _controller.dismissFailedLink(failure.url),
          ),
        for (final job in _controller.jobs)
          DownloadJobCard(
            key: ValueKey(job.id),
            job: job,
            events: _controller.eventsFor(job.id),
            isExpanded: _controller.isExpanded(job.id),
            onToggleHistory: () => _controller.toggleHistory(job),
            onCancel: () => _controller.cancel(job),
            onRetry: () => _controller.retry(job),
            onDiscardVideo: () => _controller.discardVideo(job),
          ),
        ...peerFinished,
      ],
    );
  }

  Future<void> _pasteFromClipboard() async {
    final ClipboardData? data;
    try {
      data = await Clipboard.getData(Clipboard.kTextPlain);
    } on PlatformException {
      return;
    }
    if (!mounted || _controller.isEnqueuing) return;
    final pasted = data?.text?.trim() ?? '';
    if (pasted.isEmpty) return;
    _url.value = TextEditingValue(
      text: pasted,
      selection: TextSelection.collapsed(offset: pasted.length),
    );
  }

  Future<void> _submit() async {
    // O teclado envia mesmo com o botão desabilitado.
    if (_controller.isEnqueuing) return;
    final url = _url.text;
    final wasEnqueued = await _controller.addUrl(url);
    // A aba pode ter sido trocada durante a consulta; um texto editado fica.
    if (wasEnqueued && mounted && _url.text == url) _url.clear();
  }
}
