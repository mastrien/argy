import 'package:flutter/material.dart';

import '../theme/argy_smooth_palette.dart';
import 'smooth_badge.dart';

final class SmoothTabItem<T> {
  const SmoothTabItem({
    required this.id,
    required this.label,
    this.icon,
    this.badgeCount,
    this.isEnabled = true,
  });

  final T id;
  final String label;
  final IconData? icon;
  final int? badgeCount;
  final bool isEnabled;
}

class SmoothAnimatedTabs<T> extends StatelessWidget {
  const SmoothAnimatedTabs({
    required this.items,
    required this.activeId,
    required this.onChanged,
    super.key,
  });

  final List<SmoothTabItem<T>> items;
  final T activeId;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = ArgySmoothPalette.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: palette.secondary,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: palette.border),
        ),
        child: Row(
          children: [for (final item in items) _buildTab(context, item)],
        ),
      ),
    );
  }

  Widget _buildTab(BuildContext context, SmoothTabItem<T> item) {
    final palette = ArgySmoothPalette.of(context);
    final isActive = item.id == activeId;
    final color = isActive ? palette.foreground : palette.mutedForeground;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      selected: isActive,
      enabled: item.isEnabled,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: item.isEnabled ? () => onChanged(item.id) : null,
        child: AnimatedContainer(
          duration: Duration(milliseconds: reduceMotion ? 0 : 200),
          constraints: const BoxConstraints(minHeight: 36),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: isActive ? palette.card : palette.card.withValues(alpha: 0),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Opacity(
            opacity: item.isEnabled ? 1 : 0.45,
            child: _buildTabContent(item, color),
          ),
        ),
      ),
    );
  }

  Widget _buildTabContent(SmoothTabItem<T> item, Color color) {
    final count = item.badgeCount;
    return Row(
      children: [
        if (item.icon != null) ...[
          Icon(item.icon, size: 16, color: color),
          const SizedBox(width: 6),
        ],
        Text(
          item.label,
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
        if (count != null) ...[
          const SizedBox(width: 6),
          SmoothBadge(label: '$count', variant: SmoothBadgeVariant.neutral),
        ],
      ],
    );
  }
}
