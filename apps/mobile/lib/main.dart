import 'package:flutter/material.dart';

import 'adapters/shared_preferences_appearance_adapter.dart';
import 'components/argy_mobile_app.dart';
import 'components/theme/appearance_controller.dart';
import 'domain/mobile_runtime_health.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final appearance = AppearanceController(SharedPreferencesAppearanceAdapter());
  // Restaurar antes do primeiro frame evita piscar o tema padrão.
  await appearance.restore();
  runApp(
    ArgyMobileApp(
      health: evaluateMobileRuntimeHealth(argyMobileAppVersion),
      appearance: appearance,
    ),
  );
}
