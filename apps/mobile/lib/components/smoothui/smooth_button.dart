import 'package:flutter/material.dart';

import '../theme/argy_smooth_palette.dart';
import 'smooth_button_colors.dart';

enum SmoothButtonVariant { candy, soft, outline, ghost, destructive }

enum SmoothButtonSize {
  sm(height: 36, fontSize: 13, iconSize: 16, horizontalPadding: 12),
  md(height: 44, fontSize: 14, iconSize: 18, horizontalPadding: 16),
  icon(height: 44, fontSize: 14, iconSize: 20, horizontalPadding: 0);

  const SmoothButtonSize({
    required this.height,
    required this.fontSize,
    required this.iconSize,
    required this.horizontalPadding,
  });

  final double height;
  final double fontSize;
  final double iconSize;
  final double horizontalPadding;
}

class SmoothButton extends StatelessWidget {
  const SmoothButton({
    required this.onPressed,
    this.label,
    this.icon,
    this.semanticLabel,
    this.variant = SmoothButtonVariant.candy,
    this.size = SmoothButtonSize.md,
    this.isLoading = false,
    super.key,
  }) : assert(label != null || (icon != null && semanticLabel != null));

  final VoidCallback? onPressed;
  final String? label;
  final IconData? icon;
  final String? semanticLabel;
  final SmoothButtonVariant variant;
  final SmoothButtonSize size;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final isEnabled = onPressed != null && !isLoading;
    final colors = SmoothButtonColors.resolve(
      ArgySmoothPalette.of(context),
      variant,
      isEnabled: isEnabled || isLoading,
    );
    final radius = BorderRadius.circular(
      size == SmoothButtonSize.icon ? size.height : 10,
    );
    return Semantics(
      button: true,
      enabled: isEnabled,
      label: semanticLabel,
      child: Ink(
        decoration: colors.toDecoration(radius),
        child: InkWell(
          borderRadius: radius,
          onTap: isEnabled ? onPressed : null,
          child: _buildContent(colors.foreground),
        ),
      ),
    );
  }

  Widget _buildContent(Color color) {
    final isIconOnly = size == SmoothButtonSize.icon;
    return ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: size.height,
        minWidth: size.height,
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: size.horizontalPadding),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Opacity(
              opacity: isLoading ? 0 : 1,
              child: _buildLabelRow(color, isIconOnly),
            ),
            if (isLoading)
              SizedBox.square(
                dimension: size.iconSize,
                child: CircularProgressIndicator(strokeWidth: 2, color: color),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildLabelRow(Color color, bool isIconOnly) {
    final text = label;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) Icon(icon, size: size.iconSize, color: color),
        if (icon != null && text != null && !isIconOnly)
          const SizedBox(width: 6),
        if (text != null && !isIconOnly)
          Flexible(
            child: Text(
              text,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: size.fontSize,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
      ],
    );
  }
}
