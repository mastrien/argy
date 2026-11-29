import 'package:flutter/material.dart';

import '../domain/mobile_runtime_health.dart';
import 'argy_bootstrap_screen.dart';

class ArgyMobileApp extends StatelessWidget {
  const ArgyMobileApp({required this.health, super.key});

  final MobileRuntimeHealth health;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: health.appName,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: Brightness.dark),
      home: ArgyBootstrapScreen(health: health),
    );
  }
}
