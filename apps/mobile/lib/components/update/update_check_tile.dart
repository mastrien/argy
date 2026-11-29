import 'package:flutter/material.dart';

import '../smoothui/smooth_button.dart';
import '../theme/argy_smooth_palette.dart';
import 'update_controller.dart';

/// Botão manual "Verificar atualizações" da tela de Configurações.
class UpdateCheckTile extends StatelessWidget {
  const UpdateCheckTile({
    required this.controller,
    required this.currentVersion,
    super.key,
  });

  final UpdateController controller;
  final String currentVersion;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final palette = ArgySmoothPalette.of(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SmoothButton(
              label: 'Verificar atualizações',
              variant: SmoothButtonVariant.outline,
              isLoading: controller.phase == UpdatePhase.checking,
              onPressed: controller.isBusy ? null : controller.checkManually,
            ),
            const SizedBox(height: 8),
            Text(
              _statusText(),
              style: TextStyle(color: palette.mutedForeground, fontSize: 12),
            ),
          ],
        );
      },
    );
  }

  String _statusText() => switch (controller.phase) {
    UpdatePhase.upToDate =>
      'Você já está na versão mais recente ($currentVersion).',
    UpdatePhase.checking => 'Verificando...',
    UpdatePhase.error => controller.errorMessage ?? 'Falha ao verificar.',
    UpdatePhase.available =>
      'Versão ${controller.manifest?.version} disponível.',
    _ => 'Versão instalada: $currentVersion',
  };
}
