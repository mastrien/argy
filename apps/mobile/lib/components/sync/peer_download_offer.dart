import 'package:flutter/material.dart';

import '../../domain/argy_error.dart';
import '../../domain/media/media_item.dart';
import '../../services/sync/peer_downloader.dart';

const String missingAudioHint = 'O áudio desta faixa está só no computador.';

/// Avisa que a faixa não toca aqui e oferece trazê-la do computador.
Future<void> offerPeerDownload(
  BuildContext context,
  MediaItem item, {
  required PeerDownloader? downloader,
  VoidCallback? onDownloaded,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  void say(String message) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  if (downloader == null) {
    say(missingAudioHint);
    return;
  }
  if (downloader.isDownloading(item.id)) {
    say('"${item.title}" já está sendo baixada.');
    return;
  }
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Faixa só no computador'),
      content: Text(
        '"${item.title}" ainda não está neste aparelho. Baixar agora? O '
        'computador precisa estar com o Argy aberto, na mesma rede.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Baixar do computador'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  say('Baixando "${item.title}". Mantenha o Argy aberto.');
  try {
    await downloader.download(item.id);
    say('"${item.title}" baixada.');
    onDownloaded?.call();
  } on ArgyError catch (error) {
    say(error.message);
  }
}
