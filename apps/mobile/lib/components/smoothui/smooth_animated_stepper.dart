import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/argy_smooth_palette.dart';

enum SmoothStepStatus { pending, active, completed, cancelled, error }

final class SmoothStep {
  const SmoothStep({required this.label, required this.status, this.detail});

  final String label;
  final String? detail;
  final SmoothStepStatus status;
}

class SmoothAnimatedStepper extends StatelessWidget {
  const SmoothAnimatedStepper({required this.steps, super.key});

  final List<SmoothStep> steps;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [for (final step in steps) _SmoothStepTile(step: step)],
    );
  }
}

class _SmoothStepTile extends StatelessWidget {
  const _SmoothStepTile({required this.step});

  final SmoothStep step;

  @override
  Widget build(BuildContext context) {
    final palette = ArgySmoothPalette.of(context);
    final detail = step.detail;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.card,
        border: Border.all(color: palette.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          _buildStatusIcon(context, palette),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  step.label,
                  style: TextStyle(color: palette.foreground, fontSize: 13),
                ),
                if (detail != null)
                  Text(
                    detail,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: palette.mutedForeground,
                      fontSize: 11,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusIcon(BuildContext context, ArgySmoothPalette palette) {
    final (icon, color, semantics) = switch (step.status) {
      SmoothStepStatus.pending => (
        LucideIcons.clock,
        palette.mutedForeground,
        'Pendente',
      ),
      SmoothStepStatus.active => (
        LucideIcons.loaderCircle,
        palette.brandInk,
        'Em andamento',
      ),
      SmoothStepStatus.completed => (
        LucideIcons.circleCheck,
        palette.greenInk,
        'Concluído',
      ),
      SmoothStepStatus.cancelled => (
        LucideIcons.ban,
        palette.amberInk,
        'Cancelado',
      ),
      SmoothStepStatus.error => (
        LucideIcons.circleAlert,
        palette.destructiveInk,
        'Erro',
      ),
    };
    if (step.status == SmoothStepStatus.active &&
        !MediaQuery.disableAnimationsOf(context)) {
      return SizedBox.square(
        dimension: 18,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: color,
          semanticsLabel: semantics,
        ),
      );
    }
    return Icon(icon, size: 18, color: color, semanticLabel: semantics);
  }
}
