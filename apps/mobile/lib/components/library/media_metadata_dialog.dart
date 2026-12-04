import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/argy_error.dart';
import '../../domain/media/media_duration_label.dart';
import '../../domain/media/media_item.dart';
import '../../domain/media/media_metadata_edit.dart';
import '../../domain/media/media_playback_padding.dart';
import '../smoothui/smooth_alert.dart';
import '../theme/argy_smooth_palette.dart';

/// Limite generoso para uma tag; evita valores que estourariam o comando.
const int maxMetadataFieldLength = 300;

/// Edita título e autor (ou coleção). Enquanto grava, não pode ser fechado; se
/// falhar, mantém o que foi digitado e mostra o motivo.
class MediaMetadataDialog extends StatefulWidget {
  const MediaMetadataDialog({
    required this.item,
    required this.onSave,
    super.key,
  });

  final MediaItem item;
  final Future<void> Function(MediaMetadataEdit edit) onSave;

  @override
  State<MediaMetadataDialog> createState() => _MediaMetadataDialogState();
}

class _MediaMetadataDialogState extends State<MediaMetadataDialog> {
  late final TextEditingController _title = TextEditingController(
    text: widget.item.title,
  );
  late final TextEditingController _author = TextEditingController(
    text: widget.item.author,
  );
  late final TextEditingController _startPadding = TextEditingController(
    text: widget.item.playbackStartSeconds > 0
        ? formatPlaybackPaddingField(widget.item.playbackStartSeconds)
        : '',
  );
  late final TextEditingController _endPadding = TextEditingController(
    text: formatPlaybackPaddingField(widget.item.playbackEndSeconds),
  );
  static final List<TextInputFormatter> _lengthLimit = [
    LengthLimitingTextInputFormatter(maxMetadataFieldLength),
  ];

  bool _isSaving = false;
  String? _errorMessage;

  @override
  void dispose() {
    _title.dispose();
    _author.dispose();
    _startPadding.dispose();
    _endPadding.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isSaving,
      child: AlertDialog(
        // Com o teclado aberto, o conteúdo precisa rolar.
        scrollable: true,
        title: const Text('Editar informações'),
        content: _buildFields(),
        actions: [
          TextButton(
            onPressed: _isSaving ? null : () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: _isSaving ? null : _save,
            child: Text(_isSaving ? 'Salvando...' : 'Salvar'),
          ),
        ],
      ),
    );
  }

  Widget _buildFields() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _title,
          enabled: !_isSaving,
          inputFormatters: _lengthLimit,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Título'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _author,
          enabled: !_isSaving,
          inputFormatters: _lengthLimit,
          decoration: InputDecoration(
            labelText: authorFieldLabel(widget.item.category),
          ),
        ),
        const SizedBox(height: 12),
        _buildPaddingRow(),
        const SizedBox(height: 4),
        Text(
          'Corte de reprodução opcional (mm:ss ou segundos). '
          'Duração: ${formatMediaDurationLabel(widget.item.durationSeconds)}.',
          style: TextStyle(
            fontSize: 12,
            color: ArgySmoothPalette.of(context).mutedForeground,
          ),
        ),
        if (_isSaving) ...const [
          SizedBox(height: 12),
          LinearProgressIndicator(),
        ],
        if (_errorMessage case final message?) ...[
          const SizedBox(height: 12),
          SmoothAlert(
            variant: SmoothAlertVariant.destructive,
            title: 'Não foi possível salvar',
            description: message,
          ),
        ],
      ],
    );
  }

  Widget _buildPaddingRow() => Row(
    children: [
      Expanded(
        child: TextField(
          controller: _startPadding,
          enabled: !_isSaving,
          keyboardType: TextInputType.datetime,
          decoration: const InputDecoration(
            labelText: 'Início',
            hintText: '0:00',
          ),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: TextField(
          controller: _endPadding,
          enabled: !_isSaving,
          keyboardType: TextInputType.datetime,
          decoration: InputDecoration(
            labelText: 'Fim',
            hintText: formatMediaDurationLabel(widget.item.durationSeconds),
          ),
        ),
      ),
    ],
  );

  Future<void> _save() async {
    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });
    String? failure;
    try {
      final padding = validateMediaPlaybackPadding(
        startSeconds: parsePlaybackTimestampSeconds(_startPadding.text) ?? 0,
        endSeconds: parsePlaybackTimestampSeconds(_endPadding.text),
        durationSeconds: widget.item.durationSeconds,
      );
      final edit = MediaMetadataEdit(
        title: _title.text,
        author: _author.text,
        playbackStartSeconds: padding.startSeconds,
        playbackEndSeconds: padding.endSeconds,
      );
      await widget.onSave(edit);
    } on ArgyError catch (error) {
      failure = error.message;
    } on Object catch (error) {
      // Sem isto o diálogo ficaria preso em "Salvando".
      failure = 'Falha inesperada: $error';
    }
    if (!mounted) return;
    if (failure == null) return Navigator.pop(context);
    setState(() {
      _isSaving = false;
      _errorMessage = failure;
    });
  }
}
