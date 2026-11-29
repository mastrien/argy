import 'package:flutter/material.dart';

import '../../domain/navigation/mobile_navigation_section.dart';
import '../theme/argy_smooth_palette.dart';

class SectionEmptyState extends StatelessWidget {
  const SectionEmptyState({required this.section, super.key});

  final MobileNavigationSection section;

  @override
  Widget build(BuildContext context) {
    final palette = ArgySmoothPalette.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Text(
          'A área de ${section.title} ainda não está disponível nesta versão.',
          textAlign: TextAlign.center,
          style: TextStyle(color: palette.mutedForeground),
        ),
      ),
    );
  }
}
