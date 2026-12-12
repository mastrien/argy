import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../services/sync/sync_connection.dart';
import '../smoothui/smooth_alert.dart';
import 'sync_controller.dart';
import 'sync_scanner_screen.dart';

class SyncScreen extends StatefulWidget {
  const SyncScreen({
    required this.connection,
    this.scannerBuilder = buildCameraScanner,
    super.key,
  });

  final SyncConnection connection;
  final SyncScannerBuilder scannerBuilder;

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  late final SyncController _controller = SyncController(widget.connection);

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
          title: 'Sem conexão com o computador',
          description: message,
        ),
        const SizedBox(height: 16),
      ],
      if (isBusy) const LinearProgressIndicator(),
      if (pairing == null) ...[
        const Text(
          'No computador, abra as configurações do Argy, ligue a sincronização '
          'e leia o código com este aparelho. Os dois precisam estar na mesma '
          'rede.',
        ),
      ] else
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            _controller.isReachable
                ? LucideIcons.circleCheck
                : LucideIcons.wifiOff,
          ),
          title: Text(pairing.name),
          subtitle: Text(
            _controller.isReachable
                ? 'Conectado em ${pairing.urls.first.host}'
                : isBusy
                ? 'Procurando o computador'
                : 'Pareado, mas fora de alcance',
          ),
        ),
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: isBusy ? null : _scan,
        icon: const Icon(LucideIcons.scanQrCode),
        label: Text(pairing == null ? 'Ler QR do computador' : 'Ler outro QR'),
      ),
      if (pairing != null) ...[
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
