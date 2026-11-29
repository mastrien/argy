import 'package:flutter/material.dart';

import '../smoothui/smooth_button.dart';
import '../smoothui/smooth_progress_bar.dart';
import '../theme/argy_smooth_palette.dart';
import 'update_controller.dart';

class UpdateNotificationBanner extends StatelessWidget {
  const UpdateNotificationBanner({required this.controller, super.key});

  final UpdateController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (!controller.shouldShowBanner) return const SizedBox.shrink();
        final palette = ArgySmoothPalette.of(context);
        return Material(
          color: palette.card,
          shape: Border(bottom: BorderSide(color: palette.border)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: _buildContent(palette),
          ),
        );
      },
    );
  }

  Widget _buildContent(ArgySmoothPalette palette) {
    final version = controller.manifest?.version ?? '';
    return switch (controller.phase) {
      UpdatePhase.available => _row(
        palette,
        'Nova versão $version disponível.',
        actions: [
          SmoothButton(
            label: 'Atualizar',
            size: SmoothButtonSize.sm,
            onPressed: controller.startUpdate,
          ),
          _dismissButton(),
        ],
      ),
      UpdatePhase.downloading => _progress(
        'Baixando a versão $version',
        controller.progressPercent.toDouble(),
      ),
      UpdatePhase.verifying => _progress('Verificando o arquivo baixado', 100),
      UpdatePhase.installing => _row(
        palette,
        'Abrindo o instalador do Android...',
      ),
      UpdatePhase.awaitingInstallPermission => _row(
        palette,
        'Autorize o Argy a instalar atualizações nas configurações do Android.',
        actions: [
          SmoothButton(
            label: 'Abrir configurações',
            size: SmoothButtonSize.sm,
            variant: SmoothButtonVariant.outline,
            onPressed: controller.openInstallPermissionSettings,
          ),
          SmoothButton(
            label: 'Continuar',
            size: SmoothButtonSize.sm,
            onPressed: controller.continueAfterPermission,
          ),
        ],
      ),
      UpdatePhase.error => _row(
        palette,
        controller.errorMessage ?? 'Não foi possível atualizar.',
        isError: true,
        actions: [
          SmoothButton(
            label: 'Tentar novamente',
            size: SmoothButtonSize.sm,
            onPressed: controller.retry,
          ),
          _dismissButton(),
        ],
      ),
      _ => const SizedBox.shrink(),
    };
  }

  Widget _row(
    ArgySmoothPalette palette,
    String message, {
    List<Widget> actions = const [],
    bool isError = false,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(
            message,
            style: TextStyle(
              color: isError ? palette.destructiveInk : palette.foreground,
              fontSize: 13,
            ),
          ),
        ),
        const SizedBox(width: 8),
        ...actions,
      ],
    );
  }

  Widget _progress(String label, double percent) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: SmoothProgressBar(
      value: percent,
      label: label,
      showPercentage: true,
    ),
  );

  Widget _dismissButton() => IconButton(
    tooltip: 'Dispensar aviso de atualização',
    icon: const Icon(Icons.close, size: 18),
    onPressed: controller.dismiss,
  );
}
