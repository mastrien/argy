import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../domain/navigation/mobile_navigation_section.dart';

IconData _iconFor(MobileNavigationSection section) => switch (section) {
  MobileNavigationSection.music => LucideIcons.music2,
  MobileNavigationSection.podcasts => LucideIcons.mic,
  MobileNavigationSection.playlists => LucideIcons.listMusic,
  MobileNavigationSection.downloads => LucideIcons.download,
  MobileNavigationSection.settings => LucideIcons.settings,
};

class ArgyBottomNavigation extends StatelessWidget {
  const ArgyBottomNavigation({
    required this.activeSection,
    required this.onSelected,
    super.key,
  });

  final MobileNavigationSection activeSection;
  final ValueChanged<MobileNavigationSection> onSelected;

  @override
  Widget build(BuildContext context) {
    // Medido com Roboto a 320 dp: acima disso "Downloads" quebra em duas linhas.
    // O NavigationBar, sozinho, só limita em 1.3.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.1,
      child: NavigationBar(
        selectedIndex: activeSection.index,
        onDestinationSelected: (index) =>
            onSelected(MobileNavigationSection.values[index]),
        destinations: [
          for (final section in MobileNavigationSection.values)
            NavigationDestination(
              icon: Icon(_iconFor(section)),
              label: section.navLabel,
              tooltip: section.title,
            ),
        ],
      ),
    );
  }
}
