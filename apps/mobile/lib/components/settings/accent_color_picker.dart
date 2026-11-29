import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../domain/appearance/argy_accent_color.dart';
import '../theme/argy_smooth_palette.dart';

class AccentColorPicker extends StatelessWidget {
  const AccentColorPicker({
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final ArgyAccentColor selected;
  final ValueChanged<ArgyAccentColor> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final accent in ArgyAccentColor.values)
          _buildSwatch(context, accent),
      ],
    );
  }

  Widget _buildSwatch(BuildContext context, ArgyAccentColor accent) {
    final palette = ArgySmoothPalette.of(context);
    final isSelected = accent == selected;
    return Semantics(
      button: true,
      selected: isSelected,
      label: 'Cor ${accent.label}',
      child: InkResponse(
        key: ValueKey('accent-${accent.name}'),
        onTap: () => onSelected(accent),
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Color(accent.swatchArgb),
            border: Border.all(
              width: 3,
              color: isSelected ? palette.foreground : Colors.transparent,
            ),
          ),
          child: isSelected
              ? const Icon(LucideIcons.check, size: 20, color: Colors.black)
              : null,
        ),
      ),
    );
  }
}
