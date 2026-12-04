import 'package:argy/components/argy_mobile_app.dart';
import 'package:argy/components/player/player_sheet.dart';
import 'package:argy/components/player/queue_sheet.dart';
import 'package:argy/components/theme/appearance_controller.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:argy/domain/mobile_runtime_health.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/in_memory_appearance_adapter.dart';
import '../../support/in_memory_library_ports.dart';
import '../../support/pump_with_argy_theme.dart';
import '../../support/test_playback.dart';
import '../../support/test_services.dart';

MediaItem _podcast(String id, {int position = 0}) {
  final base = sampleMediaItem(
    id,
    durationSeconds: 3000,
    category: MediaCategory.podcast,
  );
  return MediaItem(
    id: id,
    title: 'Episódio $id',
    author: 'Apresentadora',
    sourceUrl: base.sourceUrl,
    sourceProvider: base.sourceProvider,
    durationSeconds: 3000,
    category: MediaCategory.podcast,
    isCategoryManual: false,
    audioFormat: base.audioFormat,
    bitrateKbps: base.bitrateKbps,
    filePath: base.filePath,
    lastPositionSeconds: position,
    createdAtEpochMs: 1,
  );
}

Future<PlayerRig> _pumpSheet(
  WidgetTester tester,
  List<MediaItem> items, {
  String? startId,
}) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final library = InMemoryMediaLibrary(items);
  final rig = buildTestPlayback(library);
  addTearDown(rig.controller.dispose);
  await rig.controller.playTracks(items, startTrackId: startId);
  await pumpWithArgyTheme(tester, PlayerSheet(controller: rig.controller));
  await tester.pumpAndSettle();
  return rig;
}

void main() {
  testWidgets(
    'podcast: velocidades, saltos de 15 e 30 s e escolha de velocidade',
    (tester) async {
      final rig = await _pumpSheet(tester, [_podcast('a')]);

      for (final label in ['1x', '1.25x', '1.5x', '1.75x', '2x']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      for (final label in ['-30s', '-15s', '+15s', '+30s']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }

      await tester.tap(find.text('1.5x'));
      await tester.pumpAndSettle();
      expect(rig.controller.podcastRate, 1.5);
      expect(rig.player.speeds.last, 1.5);

      await tester.tap(find.text('+30s'));
      await tester.pumpAndSettle();
      expect(rig.player.seeks.last, const Duration(seconds: 30));
      await tester.tap(find.text('-15s'));
      await tester.pumpAndSettle();
      expect(rig.player.seeks.last, const Duration(seconds: 15));
    },
  );

  testWidgets('música: sem velocidade nem saltos, com anterior e próxima', (
    tester,
  ) async {
    await _pumpSheet(tester, [sampleMediaItem('m1'), sampleMediaItem('m2')]);

    expect(find.text('1.5x'), findsNothing);
    expect(find.text('+30s'), findsNothing);
    expect(find.bySemanticsLabel('Faixa anterior'), findsOneWidget);
    expect(find.bySemanticsLabel('Próxima faixa'), findsOneWidget);
  });

  testWidgets('play/pause, próxima e anterior respeitam as pontas da fila', (
    tester,
  ) async {
    final rig = await _pumpSheet(tester, [
      sampleMediaItem('m1', title: 'Primeira'),
      sampleMediaItem('m2', title: 'Segunda'),
    ]);

    await tester.tap(find.bySemanticsLabel('Pausar reprodução'));
    await tester.pumpAndSettle();
    expect(rig.controller.isPlaying, isFalse);
    expect(find.bySemanticsLabel('Retomar reprodução'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Próxima faixa'));
    await tester.pumpAndSettle();
    expect(find.text('Segunda'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Próxima faixa'));
    await tester.pumpAndSettle();
    expect(rig.controller.currentTrack!.id, 'm2');
    expect(rig.player.loadedFiles, hasLength(2));
  });

  testWidgets('aleatório alterna e mantém a faixa tocando', (tester) async {
    final rig = await _pumpSheet(tester, [
      for (var i = 0; i < 4; i++) sampleMediaItem('m$i', title: 'Faixa $i'),
    ], startId: 'm2');

    await tester.tap(find.bySemanticsLabel('Ativar modo aleatório'));
    await tester.pumpAndSettle();

    expect(rig.controller.queue.shuffleEnabled, isTrue);
    expect(rig.controller.currentTrack!.id, 'm2');
    expect(find.bySemanticsLabel('Desativar modo aleatório'), findsOneWidget);
  });

  testWidgets(
    'scrubber: soltar em um ponto grava o seek e não volta ao valor antigo',
    (tester) async {
      final rig = await _pumpSheet(tester, [_podcast('a')]);
      await tester.drag(find.byType(Slider), const Offset(150, 0));
      await tester.pumpAndSettle();

      expect(rig.player.seeks, isNotEmpty);
      final seeked = rig.player.seeks.last.inSeconds;
      expect(seeked, greaterThan(0));
      expect(tester.widget<Slider>(find.byType(Slider)).value.round(), seeked);
    },
  );

  testWidgets('fila: lista na ordem, marca a atual, troca e remove', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final items = [
      sampleMediaItem('m1', title: 'Primeira'),
      sampleMediaItem('m2', title: 'Segunda'),
      sampleMediaItem('m3', title: 'Terceira'),
    ];
    final rig = buildTestPlayback(InMemoryMediaLibrary(items));
    addTearDown(rig.controller.dispose);
    await rig.controller.playTracks(items, playlistName: 'Favoritas');
    await pumpWithArgyTheme(tester, QueueSheet(controller: rig.controller));
    await tester.pumpAndSettle();

    expect(find.text('Fila de reprodução - Favoritas'), findsOneWidget);
    expect(find.text('Tocando agora'), findsOneWidget);

    await tester.tap(find.text('Terceira'));
    await tester.pumpAndSettle();
    expect(rig.controller.currentTrack!.id, 'm3');

    await tester.tap(find.byTooltip('Remover Primeira da fila'));
    await tester.pumpAndSettle();
    expect(find.text('Primeira'), findsNothing);
    expect(rig.controller.queue.orderedTracks.map((t) => t.id), ['m2', 'm3']);
  });

  testWidgets('fila vazia avisa', (tester) async {
    final rig = buildTestPlayback(InMemoryMediaLibrary());
    addTearDown(rig.controller.dispose);
    await pumpWithArgyTheme(tester, QueueSheet(controller: rig.controller));
    await tester.pumpAndSettle();

    expect(find.text('A fila está vazia.'), findsOneWidget);
  });

  testWidgets(
    'mini-player: mostra a faixa e o badge de retomada; tocar abre o player',
    (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final stack = TestServices(
        library: InMemoryMediaLibrary([_podcast('a', position: 745)]),
      );
      addTearDown(stack.queue.dispose);
      await tester.pumpWidget(
        ArgyMobileApp(
          health: evaluateMobileRuntimeHealth('9.8.7'),
          appearance: AppearanceController(InMemoryAppearanceAdapter()),
          services: stack.services,
        ),
      );
      expect(find.text('Nenhum áudio em reprodução'), findsOneWidget);

      await stack.playback.playTracks(stack.library.items);
      await tester.pumpAndSettle();

      expect(find.text('Episódio a'), findsOneWidget);
      expect(find.text('Retomado em 12:25'), findsOneWidget);
      await tester.tap(find.text('Episódio a'));
      await tester.pumpAndSettle();
      expect(find.byType(PlayerSheet), findsOneWidget);
      expect(find.text('+30s'), findsOneWidget);
    },
  );

  testWidgets('mini-player mostra de qual playlist a fila veio', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final stack = TestServices(
      library: InMemoryMediaLibrary([sampleMediaItem('m1', title: 'Canção')]),
    );
    addTearDown(stack.queue.dispose);
    await tester.pumpWidget(
      ArgyMobileApp(
        health: evaluateMobileRuntimeHealth('9.8.7'),
        appearance: AppearanceController(InMemoryAppearanceAdapter()),
        services: stack.services,
      ),
    );

    await stack.playback.playTracks(
      stack.library.items,
      playlistId: 'p',
      playlistName: 'Favoritas',
    );
    await tester.pumpAndSettle();

    expect(find.text('Playlist: Favoritas'), findsOneWidget);
  });

  testWidgets('soltar o scrubber chama seekTo com o valor exato', (
    tester,
  ) async {
    final rig = await _pumpSheet(tester, [_podcast('a')]);

    tester.widget<Slider>(find.byType(Slider)).onChangeEnd!(120);
    await tester.pumpAndSettle();

    expect(rig.player.seeks.last, const Duration(seconds: 120));
  });

  testWidgets('aleatório liga e desliga pela interface', (tester) async {
    final rig = await _pumpSheet(tester, [
      sampleMediaItem('m1'),
      sampleMediaItem('m2'),
      sampleMediaItem('m3'),
    ]);

    await tester.tap(find.bySemanticsLabel('Ativar modo aleatório'));
    await tester.pumpAndSettle();
    expect(rig.controller.queue.shuffleEnabled, isTrue);

    await tester.tap(find.bySemanticsLabel('Desativar modo aleatório'));
    await tester.pumpAndSettle();
    expect(rig.controller.queue.shuffleEnabled, isFalse);
    expect(rig.controller.queue.orderedTracks.map((t) => t.id), [
      'm1',
      'm2',
      'm3',
    ]);
  });

  testWidgets('erro de reprodução aparece no player e no mini-player', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final stack = TestServices(
      library: InMemoryMediaLibrary([sampleMediaItem('m1', title: 'Canção')]),
    );
    addTearDown(stack.queue.dispose);
    stack.player.failsOnLoad = true;
    await tester.pumpWidget(
      ArgyMobileApp(
        health: evaluateMobileRuntimeHealth('9.8.7'),
        appearance: AppearanceController(InMemoryAppearanceAdapter()),
        services: stack.services,
      ),
    );

    await stack.playback.playTracks(stack.library.items);
    await tester.pumpAndSettle();

    expect(find.text('arquivo ausente'), findsOneWidget);
    await tester.tap(find.text('Canção'));
    await tester.pumpAndSettle();
    expect(find.text('Não foi possível reproduzir'), findsOneWidget);
  });

  testWidgets('scrubber no PlayerSheet respeita padding de início e fim', (
    tester,
  ) async {
    final rig = await _pumpSheet(tester, [
      sampleMediaItem(
        'pad',
        title: 'Com Padding',
        durationSeconds: 240,
        playbackStartSeconds: 10,
        playbackEndSeconds: 202,
      ),
    ]);

    expect(find.text('00:10'), findsOneWidget);
    expect(find.text('03:22'), findsOneWidget);
    final slider = tester.widget<Slider>(find.byType(Slider));
    expect((slider.min, slider.max), (10, 202));

    slider.onChangeEnd!(120);
    await tester.pumpAndSettle();
    expect(rig.player.seeks.last, const Duration(seconds: 120));
  });
}
