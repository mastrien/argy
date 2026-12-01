import 'package:argy/adapters/downloads/local_download_workspace.dart';
import 'package:argy/adapters/downloads/method_channel_download_keep_alive.dart';
import 'package:argy/adapters/downloads/method_channel_media_tools.dart';
import 'package:argy/adapters/shared_preferences_theme_mode_adapter.dart';
import 'package:argy/domain/mobile_runtime_health.dart';
import 'support/fake_update_ports.dart';
import 'package:argy/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  testWidgets('entrypoint restaura a aparência antes do primeiro frame', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.withData({themeModeStorageKey: 'light'});

    await tester.runAsync(
      () => app.bootstrapArgyApp(
        databaseFactoryFfi,
        inMemoryDatabasePath,
        workspace: const LocalDownloadWorkspace(
          stagingRoot: '/nonexistent/staging',
          coversRoot: '/nonexistent/covers',
        ),
        tools: MethodChannelMediaTools(),
        updates: UpdateRig().controller,
        attachMediaSession: (_) async {},
        keepAlive: MethodChannelDownloadKeepAlive(),
      ),
    );
    await tester.pump();

    final context = tester.element(find.byType(NavigationBar));
    expect(Theme.of(context).brightness, Brightness.light);

    await tester.tap(find.text('Ajustes'));
    await tester.pumpAndSettle();

    expect(find.text('Versão $argyMobileAppVersion'), findsOneWidget);
  });
}
