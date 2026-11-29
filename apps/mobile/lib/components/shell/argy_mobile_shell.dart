import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/navigation/mobile_navigation_section.dart';
import '../../domain/playback/mini_player_track.dart';
import '../theme/argy_smooth_palette.dart';
import 'argy_bottom_navigation.dart';
import 'mini_player_dock.dart';

typedef MobileSectionBuilder =
    Widget Function(BuildContext context, MobileNavigationSection section);

class ArgyMobileShell extends StatefulWidget {
  const ArgyMobileShell({
    required this.sectionBuilder,
    this.initialSection = MobileNavigationSection.downloads,
    this.track,
    this.onTogglePlay,
    this.onOpenPlayer,
    this.banner,
    super.key,
  });

  final MobileSectionBuilder sectionBuilder;
  final MobileNavigationSection initialSection;
  final MiniPlayerTrack? track;
  final VoidCallback? onTogglePlay;
  final VoidCallback? onOpenPlayer;
  final Widget? banner;

  @override
  State<ArgyMobileShell> createState() => _ArgyMobileShellState();
}

class _ArgyMobileShellState extends State<ArgyMobileShell> {
  late MobileNavigationSection _section = widget.initialSection;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ?widget.banner,
              _buildHeader(context),
              // Cada seção rola dentro deste espaço; a barra inferior não rola.
              Expanded(
                child: KeyedSubtree(
                  key: ValueKey(_section),
                  child: widget.sectionBuilder(context, _section),
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MiniPlayerDock(
              track: widget.track,
              onTogglePlay: widget.onTogglePlay,
              onOpen: widget.onOpenPlayer,
            ),
            ArgyBottomNavigation(
              activeSection: _section,
              onSelected: (next) => setState(() => _section = next),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final palette = ArgySmoothPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              _section.title,
              style: TextStyle(
                color: palette.foreground,
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            _section.description,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: palette.mutedForeground, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
