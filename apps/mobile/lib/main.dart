import 'package:flutter/material.dart';

import 'components/argy_mobile_app.dart';
import 'domain/mobile_runtime_health.dart';

void main() {
  runApp(
    ArgyMobileApp(health: evaluateMobileRuntimeHealth(argyMobileAppVersion)),
  );
}
