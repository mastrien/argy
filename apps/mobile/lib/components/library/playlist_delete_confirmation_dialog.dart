import 'package:flutter/material.dart';

import '../../domain/media/playlist_summary.dart';
import '../smoothui/smooth_button.dart';
import '../theme/argy_smooth_palette.dart';

String _describeTrackCount(int trackCount) => switch (trackCount) {
  0 => 'vazia',
  1 => '1 faixa',
  _ => '$trackCount faixas',
};

Future<bool> confirmPlaylistDeletion(
  BuildContext context,
  PlaylistSummary playlist,
) async {
  final first = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final palette = ArgySmoothPalette.of(dialogContext);
      return AlertDialog(
        title: const Text('Excluir playlist?'),
        content: Text(
          'Deseja excluir a playlist "${playlist.name}"? '
          'As músicas continuam salvas na sua biblioteca.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: palette.destructive),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Continuar'),
          ),
        ],
      );
    },
  );
  if (first != true || !context.mounted) return false;

  final second = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Confirmar exclusão definitiva'),
      content: Text(
        'Tem certeza que deseja excluir "${playlist.name}" '
        '(${_describeTrackCount(playlist.trackCount)})? '
        'Esta ação não pode ser desfeita.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancelar'),
        ),
        SmoothButton(
          label: 'Excluir playlist',
          variant: SmoothButtonVariant.destructive,
          size: SmoothButtonSize.sm,
          onPressed: () => Navigator.pop(dialogContext, true),
        ),
      ],
    ),
  );
  return second == true;
}
