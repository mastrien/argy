import 'package:flutter/material.dart';

import '../theme/argy_smooth_palette.dart';

class SectionEmptyStateMessage extends StatelessWidget {
  const SectionEmptyStateMessage({required this.message, super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final palette = ArgySmoothPalette.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(color: palette.mutedForeground),
        ),
      ),
    );
  }
}
