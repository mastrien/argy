import 'dart:async';

import 'package:argy/components/downloads/download_job_card.dart';
import 'package:argy/components/downloads/downloads_section.dart';
import 'package:argy/components/library/media_item_tile.dart';
import 'package:argy/components/sync/peer_download_scope.dart';
import 'package:argy/components/sync/peer_tracks_screen.dart';
import 'package:argy/domain/appearance/argy_accent_color.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/downloads/download_job.dart';
import 'package:argy/domain/downloads/download_job_stage.dart';
import 'package:argy/domain/media/audio_output_format.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:argy/services/sync/sync_media_ports.dart';
import 'package:argy/components/theme/build_argy_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/entry_test_data.dart';
import '../../support/fake_peer_download.dart';
import '../../support/test_services.dart';

DownloadJob _finishedJob() => const DownloadJob(
  id: 'd',
  sourceUrl: 'https://youtu.be/d',
  sourceProvider: MediaSourceProvider.youtube,
  title: 'Antiga',
  author: 'Canal',
  audioFormat: AudioOutputFormat.mp3,
  bitrateKbps: 320,
  stage: DownloadJobStage.completed,
  progressPercent: 100,
  tempVideoDeleted: true,
  statusMessage: 'Concluído',
  createdAtEpochMs: 1,
  updatedAtEpochMs: 1,
);

void main() {
  late PeerDownloadRig rig;

  setUp(() async {
    rig = PeerDownloadRig();
    await rig.pair();
    rig.media.items.addAll([entryItem('a'), entryItem('b')]);
    rig.computerHas(['a', 'b']);
  });

  Future<void> pump(
    WidgetTester tester,
    Widget home, {
    Brightness brightness = Brightness.dark,
  }) async {
    await tester.pumpWidget(
      PeerDownloadScope(
        downloader: rig.downloader,
        child: MaterialApp(
          theme: buildArgyTheme(
            brightness: brightness,
            accent: ArgyAccentColor.pink,
          ),
          home: home,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Widget tile(void Function() onDownloaded) => Scaffold(
    body: MediaItemTile(
      item: entryItem('a'),
      actions: const [],
      onAction: (_) {},
      onTap: () {},
      onDownloaded: onDownloaded,
    ),
  );

  testWidgets('tocar numa faixa só do computador oferece baixar', (
    tester,
  ) async {
    var reloads = 0;
    await pump(tester, tile(() => reloads++));

    await tap(tester, find.text('Faixa a'));
    await tap(tester, find.text('Cancelar'));
    expect(rig.transfers.requested, isEmpty);

    await tap(tester, find.text('Faixa a'));
    await tap(tester, find.text('Baixar do computador'));

    expect(rig.media.items.first.hasLocalAudio, isTrue);
    expect(reloads, 1);
    expect(find.text('"Faixa a" baixada.'), findsOneWidget);
  });

  testWidgets('durante o download a linha avisa e não oferece outro', (
    tester,
  ) async {
    final gate = rig.transfers.gate = Completer<void>();
    await pump(tester, tile(() {}));
    await tap(tester, find.text('Faixa a'));
    await tester.tap(find.text('Baixar do computador'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Baixando do computador - '), findsOneWidget);

    await tester.tap(find.text('Faixa a'));
    await tester.pumpAndSettle();
    expect(find.text('Faixa só no computador'), findsNothing);
    expect(find.text('"Faixa a" já está sendo baixada.'), findsOneWidget);

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.textContaining('Baixando do computador - '), findsNothing);
    expect(rig.transfers.requested, hasLength(1));
  });

  testWidgets('o título da tela não é cortado em aparelho estreito', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(360, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await pump(tester, PeerTracksScreen(downloader: rig.downloader));

    final title = tester.renderObject<RenderParagraph>(
      find.text('Músicas em um só aparelho'),
    );
    expect(title.didExceedMaxLines, isFalse);
    expect(tester.getRect(find.byType(FittedBox)).right, lessThan(360));
  });

  testWidgets('o aviso mostra por que não baixou', (tester) async {
    rig.transfers.failures[SyncMediaKind.audio] = const ArgyNetworkError(
      'sem rede',
    );
    await pump(tester, tile(() {}));

    await tap(tester, find.text('Faixa a'));
    await tap(tester, find.text('Baixar do computador'));

    expect(find.text('sem rede'), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    testWidgets('a tela baixa uma faixa ou todas no ${brightness.name}', (
      tester,
    ) async {
      await pump(
        tester,
        PeerTracksScreen(downloader: rig.downloader),
        brightness: brightness,
      );
      expect(find.text('Só no computador (2)'), findsOneWidget);
      expect(find.text('Só neste aparelho (0)'), findsOneWidget);

      await tap(tester, find.byTooltip('Baixar Faixa b'));
      expect(find.text('Só no computador (1)'), findsOneWidget);

      rig.media.items[1] = entryItem('b');
      await tap(tester, find.byTooltip('Atualizar'));
      await tap(tester, find.text('Baixar todas'));
      expect(find.text('Nada para baixar.'), findsOneWidget);
    });
  }

  testWidgets('um problema de uma faixa não impede as outras', (tester) async {
    await pump(tester, PeerTracksScreen(downloader: rig.downloader));
    // A primeira sumiu daqui depois de a lista ter sido montada.
    rig.media.items.removeAt(0);

    await tap(tester, find.text('Baixar todas'));

    expect(rig.media.items.single.hasLocalAudio, isTrue);
    expect(find.textContaining('não está mais na biblioteca'), findsOneWidget);
  });

  testWidgets('Downloads mostra o que veio do computador, em andamento no '
      'topo', (tester) async {
    final services = TestServices();
    addTearDown(services.queue.dispose);
    await services.jobs.insertJob(_finishedJob());
    final gate = rig.transfers.gate = Completer<void>();
    await pump(tester, Scaffold(body: DownloadsSection(queue: services.queue)));
    final running = rig.downloader.download('a');
    await tester.pump();
    await tester.pump();
    expect(find.text('Baixando do computador'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Baixando do computador')).dy,
      lessThan(tester.getTopLeft(find.byType(DownloadJobCard).first).dy),
    );

    gate.complete();
    await running;
    await tester.pumpAndSettle();
    expect(find.text('Baixada do computador'), findsOneWidget);

    rig.transfers
      ..gate = null
      ..failures[SyncMediaKind.audio] = const ArgyNetworkError('sem rede');
    await expectLater(rig.downloader.download('b'), throwsA(isA<ArgyError>()));
    await tester.pumpAndSettle();
    expect(find.text('sem rede'), findsOneWidget);
  });

  testWidgets('para depois da faixa que está chegando', (tester) async {
    final gate = rig.transfers.gate = Completer<void>();
    await pump(tester, PeerTracksScreen(downloader: rig.downloader));

    await tester.tap(find.text('Baixar todas'));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('Parar depois desta faixa'));
    gate.complete();
    await tester.pumpAndSettle();

    expect(rig.transfers.requested, hasLength(1));
    expect(find.text('Só no computador (1)'), findsOneWidget);
  });

  testWidgets('mostra por que não conseguiu comparar', (tester) async {
    await rig.pairings.clear();

    await pump(tester, PeerTracksScreen(downloader: rig.downloader));

    expect(find.text('Nenhum computador pareado.'), findsOneWidget);
    expect(find.textContaining('Só no computador'), findsNothing);
  });
}
