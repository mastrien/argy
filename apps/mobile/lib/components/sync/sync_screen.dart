import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../domain/sync/sync_pairing.dart';
import '../../services/sync/sync_runner.dart';
import '../smoothui/smooth_alert.dart';
import 'sync_controller.dart';
import 'sync_scanner_screen.dart';

class SyncScreen extends StatefulWidget {
  const SyncScreen({
    required this.runner,
    this.scannerBuilder = buildCameraScanner,
    super.key,
  });

  final SyncRunner runner;
  final SyncScannerBuilder scannerBuilder;

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  late final SyncController _controller = SyncController(widget.runner);

  @override
  void initState() {
    super.initState();
    unawaited(_controller.load());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (context) =>
            SyncScannerScreen(scannerBuilder: widget.scannerBuilder),
      ),
    );
    if (code != null) await _controller.pair(code);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Sincronizar com o computador')),
    body: ListenableBuilder(
      listenable: _controller,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.all(16),
        children: _buildContent(),
      ),
    ),
  );

  List<Widget> _buildContent() {
    final pairing = _controller.pairing;
    final isBusy = _controller.isBusy;
    return [
      if (_controller.errorMessage case final message?) ...[
        SmoothAlert(
          variant: SmoothAlertVariant.destructive,
          title: 'Não foi possível sincronizar',
          description: message,
        ),
        const SizedBox(height: 16),
      ],
      if (isBusy) const LinearProgressIndicator(),
      if (pairing == null)
        const Text(
          'No computador, abra as configurações do Argy, ligue a sincronização '
          'e leia o código com este aparelho. Os dois precisam estar na mesma '
          'rede.',
        )
      else
        _buildStatus(pairing),
      const SizedBox(height: 8),
      const Text(
        'O tráfego não é criptografado: sincronize só em uma rede sua.',
      ),
      if (_controller.summary case final summary?) ...[
        const SizedBox(height: 16),
        SmoothAlert(
          variant: summary.isComplete
              ? SmoothAlertVariant.success
              : SmoothAlertVariant.warning,
          title: summary.isComplete
              ? 'Sincronizado'
              : 'Sincronizado em parte: tente de novo',
          description: describeSyncSummary(summary),
        ),
      ],
      const SizedBox(height: 16),
      ..._buildActions(isPaired: pairing != null),
    ];
  }

  Widget _buildStatus(SyncPairing pairing) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(
      _controller.isReachable ? LucideIcons.circleCheck : LucideIcons.wifiOff,
    ),
    title: Text(pairing.name),
    subtitle: Text(
      _controller.isReachable
          ? 'Conectado em ${pairing.urls.first.host}'
          : _controller.isBusy
          ? 'Procurando o computador'
          : 'Pareado, mas fora de alcance',
    ),
  );

  List<Widget> _buildActions({required bool isPaired}) {
    final isBusy = _controller.isBusy;
    return [
      if (isPaired) ...[
        FilledButton.icon(
          onPressed: isBusy ? null : _controller.synchronize,
          icon: const Icon(LucideIcons.refreshCw),
          label: const Text('Sincronizar agora'),
        ),
        const SizedBox(height: 8),
      ],
      OutlinedButton.icon(
        onPressed: isBusy ? null : _scan,
        icon: const Icon(LucideIcons.scanQrCode),
        label: Text(isPaired ? 'Ler outro QR' : 'Ler QR do computador'),
      ),
      if (isPaired) ...[
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: isBusy ? null : _controller.check,
          child: const Text('Testar conexão'),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: isBusy ? null : _controller.unpair,
          child: const Text('Desparear'),
        ),
      ],
    ];
  }
}

String describeSyncSummary(SyncSummary summary) {
  final changes = _describeChanges(summary);
  return summary.hasSyncedListening
      ? changes
      : '$changes O tempo ouvido não foi sincronizado desta vez.';
}

String _describeChanges(SyncSummary summary) {
  if (summary.newOnPhone + summary.newOnComputer + summary.updated == 0) {
    return 'Os dois aparelhos já estavam iguais.';
  }
  return 'Faixas novas no celular: ${summary.newOnPhone}. '
      'No computador: ${summary.newOnComputer}. '
      'Outras mudanças: ${summary.updated}.';
}
