import 'package:flutter/material.dart';

import '../../domain/downloads/link_submission_failure.dart';
import '../smoothui/smooth_alert.dart';
import '../smoothui/smooth_button.dart';

class FailedLinkCard extends StatelessWidget {
  const FailedLinkCard({
    required this.failure,
    required this.onRetry,
    required this.onDismiss,
    super.key,
  });

  final LinkSubmissionFailure failure;
  final VoidCallback? onRetry;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: SmoothAlert(
        variant: SmoothAlertVariant.destructive,
        title: 'Não foi possível adicionar o link',
        description: '${failure.url}\n${failure.reason}',
        action: Wrap(
          spacing: 8,
          children: [
            SmoothButton(
              label: 'Tentar novamente',
              size: SmoothButtonSize.sm,
              variant: SmoothButtonVariant.outline,
              onPressed: onRetry,
            ),
            SmoothButton(
              label: 'Dispensar',
              size: SmoothButtonSize.sm,
              variant: SmoothButtonVariant.ghost,
              onPressed: onDismiss,
            ),
          ],
        ),
      ),
    );
  }
}
