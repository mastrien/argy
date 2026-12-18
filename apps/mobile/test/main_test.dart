import 'dart:async';
import 'dart:io';

import 'package:argy/adapters/downloads/local_download_workspace.dart';
import 'package:argy/adapters/downloads/method_channel_download_keep_alive.dart';
import 'package:argy/adapters/downloads/method_channel_media_tools.dart';
import 'package:argy/adapters/shared_preferences_theme_mode_adapter.dart';
import 'package:argy/adapters/sqlite/open_argy_database.dart';
import 'package:argy/adapters/sqlite/sqlite_app_settings.dart';
import 'package:argy/adapters/sqlite/sqlite_media_library.dart';
import 'package:argy/adapters/sqlite/sqlite_peer_transfers.dart';
import 'package:argy/domain/media/audio_output_format.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:argy/domain/package/music_package_manifest.dart';
import 'package:argy/domain/sync/peer_transfer.dart';
import 'package:argy/domain/mobile_runtime_health.dart';
import 'package:argy/domain/sync/sync_pairing.dart';
import 'support/fake_download_keep_alive.dart';
import 'support/fake_media_tools.dart';
import 'support/fake_sync_ports.dart';
import 'support/fake_update_ports.dart';
import 'support/in_memory_download_workspace.dart';
import 'package:argy/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test('o temporário antigo no cache é apagado, exista ou não', () async {
    final cache = Directory.systemTemp.createTempSync('argy-legacy-');
    addTearDown(() => cache.deleteSync(recursive: true));
    final legacy = '${cache.path}/argy_staging';
    File('$legacy/dl-1/temp.mp4').createSync(recursive: true);

    await app.discardLegacyStaging(legacy);
    await app.discardLegacyStaging(legacy);

    expect(Directory(legacy).existsSync(), isFalse);
    expect(cache.existsSync(), isTrue);
  });

  testWidgets('entrypoint dá como falho o download do par interrompido', (
    tester,
  ) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final folder = Directory.systemTemp.createTempSync('argy-boot-');
    addTearDown(() => folder.deleteSync(recursive: true));
    final path = '${folder.path}/argy.sqlite';

    final statuses = await tester.runAsync(() async {
      final before = await openArgyDatabase(databaseFactoryFfi, path);
      await SqlitePeerTransfers(before).start('a', 'Faixa', 1);
      await before.close();
      await app.bootstrapArgyApp(
        databaseFactoryFfi,
        path,
        workspace: const LocalDownloadWorkspace(
          stagingRoot: '/nonexistent/staging',
          coversRoot: '/nonexistent/covers',
        ),
        tools: MethodChannelMediaTools(),
        updates: UpdateRig().controller,
        attachMediaSession: (_) async {},
        keepAlive: FakeDownloadKeepAlive(),
        syncPairings: InMemorySyncPairingStore(),
        syncBases: InMemorySyncBaseStore(),
      );
      // A mesma conexão que o app abriu.
      final after = await openArgyDatabase(databaseFactoryFfi, path);
      final transfers = await SqlitePeerTransfers(after).recent();
      await after.close();
      return [for (final transfer in transfers) transfer.status];
    });

    expect(statuses, [PeerTransferStatus.failed]);
  });

  testWidgets('entrypoint liga o segundo plano à fila e ao voltar ao app', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final keepAlive = FakeDownloadKeepAlive();
    final tools = FakeMediaTools(InMemoryDownloadWorkspace())
      ..probeGate = Completer<void>();
    await tester.runAsync(
      () => app.bootstrapArgyApp(
        databaseFactoryFfi,
        inMemoryDatabasePath,
        workspace: const LocalDownloadWorkspace(
          stagingRoot: '/nonexistent/staging',
          coversRoot: '/nonexistent/covers',
        ),
        tools: tools,
        updates: UpdateRig().controller,
        attachMediaSession: (_) async {},
        keepAlive: keepAlive,
        syncPairings: InMemorySyncPairingStore(),
        syncBases: InMemorySyncBaseStore(),
      ),
    );
    await tester.pump();

    // O banco responde fora do relógio falso: alterna espera real e quadros.
    Future<void> pumpUntil(bool Function() isDone) async {
      for (var i = 0; i < 100 && !isDone(); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    await tester.tap(find.text('Downloads').last);
    await pumpUntil(() => find.byType(TextField).evaluate().isNotEmpty);
    await tester.enterText(find.byType(TextField), 'https://youtu.be/abc');
    await tester.tap(find.byTooltip('Adicionar à fila'));
    await pumpUntil(() => keepAlive.calls.isNotEmpty);
    expect(keepAlive.calls, ['hold: 1 download em andamento']);

    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await pumpUntil(() => keepAlive.calls.length > 1);

    expect(keepAlive.calls, hasLength(2));
    expect(keepAlive.calls.last, keepAlive.calls.first);
  });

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
        syncPairings: InMemorySyncPairingStore(),
        syncBases: InMemorySyncBaseStore(),
      ),
    );
    await tester.pump();

    final context = tester.element(find.byType(NavigationBar));
    expect(Theme.of(context).brightness, Brightness.light);

    await tester.tap(find.text('Ajustes'));
    await tester.pumpAndSettle();

    expect(find.text('Versão $argyMobileAppVersion'), findsOneWidget);
  });

  testWidgets('entrypoint remove sobras .argy-import- da pasta de saída', (
    tester,
  ) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final folder = Directory.systemTemp.createTempSync('argy-import-boot-');
    addTearDown(() => folder.deleteSync(recursive: true));
    final output = Directory('${folder.path}/audio')..createSync();
    final leftover = File('${output.path}/${importTempFilePrefix}m1.mp3')
      ..writeAsBytesSync([1, 2, 3]);
    final kept = File('${output.path}/m1.mp3')..writeAsBytesSync([4, 5, 6]);
    final dbPath = '${folder.path}/argy.sqlite';

    await tester.runAsync(() async {
      final before = await openArgyDatabase(databaseFactoryFfi, dbPath);
      final current = await SqliteAppSettings(before).loadAppSettings();
      await SqliteAppSettings(
        before,
      ).saveAppSettings(current.copyWith(outputDirectory: output.path));
      await before.close();

      await app.bootstrapArgyApp(
        databaseFactoryFfi,
        dbPath,
        workspace: const LocalDownloadWorkspace(
          stagingRoot: '/nonexistent/staging',
          coversRoot: '/nonexistent/covers',
        ),
        tools: MethodChannelMediaTools(),
        updates: UpdateRig().controller,
        attachMediaSession: (_) async {},
        keepAlive: FakeDownloadKeepAlive(),
        syncPairings: InMemorySyncPairingStore(),
        syncBases: InMemorySyncBaseStore(),
      );
      final after = await openArgyDatabase(databaseFactoryFfi, dbPath);
      await after.close();
    });

    expect(leftover.existsSync(), isFalse);
    expect(kept.existsSync(), isTrue);
  });

  testWidgets('entrypoint atende os pedidos do computador pareado', (
    tester,
  ) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final asked = <String>[];
    final keepAlive = FakeDownloadKeepAlive();
    final folder = Directory.systemTemp.createTempSync('argy-peer-boot-');
    addTearDown(() => folder.deleteSync(recursive: true));
    final audioFile = File('${folder.path}/a.mp3')..writeAsBytesSync([1, 2]);
    final dbPath = '${folder.path}/argy.sqlite';

    // Sem isto o teste responde 400 a qualquer pedido HTTP. Este é o último
    // teste: o agendamento dele reage aos ciclos de vida dos que viessem depois.
    final overrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = overrides);

    await tester.runAsync(() async {
      final before = await openArgyDatabase(databaseFactoryFfi, dbPath);
      await SqliteMediaLibrary(before).insertMediaItem(
        NewMediaItemRecord(
          id: 'a',
          title: 'Faixa A',
          author: 'Autor',
          sourceUrl: 'https://youtu.be/a',
          sourceProvider: MediaSourceProvider.youtube,
          durationSeconds: 120,
          audioFormat: AudioOutputFormat.mp3,
          bitrateKbps: 320,
          filePath: audioFile.path,
          createdAtEpochMs: 1,
        ),
      );
      await before.close();

      var sentOnce = false;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        asked.add('${request.method} ${request.uri.path}');
        if (request.uri.path == '/sync/info') {
          request.response.write(
            '{"serverId":"pc-1","name":"PC","protocolVersion":1}',
          );
        } else if (request.uri.path == '/sync/requests') {
          final body = sentOnce ? '{"requested":[]}' : '{"requested":["a"]}';
          sentOnce = true;
          request.response.write(body);
        } else {
          await request.drain<void>();
          request.response.statusCode = 200;
        }
        await request.response.close();
      });
      await app.bootstrapArgyApp(
        databaseFactoryFfi,
        dbPath,
        workspace: const LocalDownloadWorkspace(
          stagingRoot: '/nonexistent/staging',
          coversRoot: '/nonexistent/covers',
        ),
        tools: MethodChannelMediaTools(),
        updates: UpdateRig().controller,
        attachMediaSession: (_) async {},
        keepAlive: keepAlive,
        syncPairings: InMemorySyncPairingStore()
          ..pairing = SyncPairing(
            name: 'PC',
            urls: [Uri.parse('http://127.0.0.1:${server.port}')],
            token: 't',
          ),
        syncBases: InMemorySyncBaseStore(),
        peerServeEvery: const Duration(milliseconds: 50),
      );
      for (
        var i = 0;
        i < 200 && !asked.contains('PUT /sync/media/a/audio');
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      // Fora da tela o agendamento para.
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      // A volta em curso termina; depois dela, nenhuma outra começa.
      await Future<void>.delayed(const Duration(milliseconds: 200));
      final askedWhenHidden = asked.length;
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(asked, hasLength(askedWhenHidden));
      await server.close(force: true);
      final after = await openArgyDatabase(databaseFactoryFfi, dbPath);
      await after.close();
    });

    expect(asked.take(3), [
      'GET /sync/info',
      'POST /sync/requests',
      'PUT /sync/media/a/audio',
    ]);
    expect(keepAlive.calls, [
      'hold: 1 faixa sendo enviada ao computador',
      'release',
    ]);
  });
}
