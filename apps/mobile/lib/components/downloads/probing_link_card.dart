import 'package:flutter/material.dart';

import '../smoothui/smooth_progress_bar.dart';
import '../theme/argy_smooth_palette.dart';

/// Mostrado entre o envio do link e a criação do job, enquanto a origem é
/// consultada.
class ProbingLinkCard extends StatelessWidget {
  const ProbingLinkCard({required this.url, super.key});

  final String url;

  @override
  Widget build(BuildContext context) {
    final palette = ArgySmoothPalette.of(context);
    final secondary = TextStyle(color: palette.mutedForeground, fontSize: 12);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            const SmoothProgressBar(
              isIndeterminate: true,
              label: 'Consultando o link...',
            ),
            Text(
              url,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: secondary,
            ),
            Text(
              'Na primeira vez do dia pode demorar mais: o app prepara e '
              'atualiza as ferramentas.',
              style: secondary,
            ),
          ],
        ),
      ),
    );
  }
}
