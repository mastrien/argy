import 'package:flutter/material.dart';

import '../../domain/navigation/mobile_navigation_section.dart';
import 'section_empty_state_message.dart';

class SectionEmptyState extends StatelessWidget {
  const SectionEmptyState({required this.section, super.key});

  final MobileNavigationSection section;

  @override
  Widget build(BuildContext context) => SectionEmptyStateMessage(
    message:
        'A área de ${section.title} ainda não está disponível nesta versão.',
  );
}
