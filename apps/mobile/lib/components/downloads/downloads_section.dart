import 'package:flutter/material.dart';

import '../../services/download_queue.dart';
import '../shell/section_empty_state_message.dart';
import '../smoothui/smooth_alert.dart';
import 'download_job_card.dart';
import 'failed_link_card.dart';
import 'downloads_controller.dart';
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
      child: TextField(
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
    );
  }

  Widget _buildJobs() {
    final hasNothingToShow =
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
      ],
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
