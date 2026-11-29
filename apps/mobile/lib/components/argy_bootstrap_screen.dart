import 'package:flutter/material.dart';

import '../domain/mobile_runtime_health.dart';

class ArgyBootstrapScreen extends StatelessWidget {
  const ArgyBootstrapScreen({required this.health, super.key});

  final MobileRuntimeHealth health;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(health.appName, style: textTheme.headlineMedium),
              const SizedBox(height: 8),
              Text('Versão ${health.appVersion}', style: textTheme.bodyMedium),
            ],
          ),
        ),
      ),
    );
  }
}
