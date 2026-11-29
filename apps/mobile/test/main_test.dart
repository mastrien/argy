import 'package:argy/adapters/shared_preferences_appearance_adapter.dart';
import 'package:argy/domain/mobile_runtime_health.dart';
import 'package:argy/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  testWidgets('entrypoint restaura a aparência antes do primeiro frame', (
    tester,
  ) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.withData({themeModeStorageKey: 'light'});

    await app.main();
    await tester.pump();

    final context = tester.element(find.byType(NavigationBar));
    expect(Theme.of(context).brightness, Brightness.light);

    await tester.tap(find.text('Ajustes'));
    await tester.pumpAndSettle();

    expect(find.text('Versão $argyMobileAppVersion'), findsOneWidget);
  });
}
