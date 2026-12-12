import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Monta a câmera; os testes trocam por um leitor falso.
typedef SyncScannerBuilder = Widget Function(ValueChanged<String> onCode);

Widget buildCameraScanner(ValueChanged<String> onCode) => MobileScanner(
  onDetect: (capture) {
    final value = capture.barcodes.firstOrNull?.rawValue;
    if (value != null && value.isNotEmpty) onCode(value);
  },
  errorBuilder: (context, error) => const Center(
    child: Padding(
      padding: EdgeInsets.all(24),
      child: Text(
        'Não foi possível usar a câmera. Libere a permissão nas '
        'configurações do Android.',
        textAlign: TextAlign.center,
      ),
    ),
  ),
);

/// Devolve pelo `Navigator` o texto do primeiro código lido.
class SyncScannerScreen extends StatefulWidget {
  const SyncScannerScreen({required this.scannerBuilder, super.key});

  final SyncScannerBuilder scannerBuilder;

  @override
  State<SyncScannerScreen> createState() => _SyncScannerScreenState();
}

class _SyncScannerScreenState extends State<SyncScannerScreen> {
  bool _isDone = false;

  // A câmera entrega o mesmo código várias vezes seguidas, e continua ligada
  // durante o "voltar": aí o `pop` fecharia a tela de baixo.
  void _finish(String code) {
    if (_isDone || !mounted) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;
    _isDone = true;
    Navigator.pop(context, code);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Ler o QR do computador')),
    body: widget.scannerBuilder(_finish),
  );
}
