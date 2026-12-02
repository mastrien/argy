import 'dart:convert';
import 'dart:io';

import 'package:argy/components/media/media_cover_thumbnail.dart';
import 'package:argy/components/media/playlist_cover_mosaic.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/playlist_summary.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../support/pump_with_argy_theme.dart';

const String _onePixelPngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4z8DwHwAFAAH/'
    'iZk9HQAAAABJRU5ErkJggg==';

Future<void> _pumpMosaic(
  WidgetTester tester,
  List<PlaylistCoverTile> covers, {
  Brightness brightness = Brightness.dark,
}) async {
  await tester.runAsync(() async {
    await pumpWithArgyTheme(
      tester,
      PlaylistCoverMosaic(
        name: 'Favoritas',
        covers: covers,
        size: MediaCoverSize.lg,
      ),
      brightness: brightness,
    );
    await Future<void>.delayed(const Duration(milliseconds: 200));
  });
  await tester.pump();
}

void main() {
  late Directory coverDirectory;

  setUp(() => coverDirectory = Directory.systemTemp.createTempSync('argy_p'));
  tearDown(() => coverDirectory.deleteSync(recursive: true));

  String writeValidCover(String name) {
    final file = File('${coverDirectory.path}/$name.png')
      ..writeAsBytesSync(base64Decode(_onePixelPngBase64));
    return file.path;
  }

  testWidgets('0 capas exibe ícone de playlist e semântica', (tester) async {
    await pumpWithArgyTheme(
      tester,
      const PlaylistCoverMosaic(name: 'Vazia', covers: []),
    );

    expect(find.byIcon(LucideIcons.listMusic), findsOneWidget);
    expect(find.bySemanticsLabel('Capa da playlist Vazia'), findsOneWidget);
  });

  testWidgets('1 capa renderiza imagem única ou fallback da categoria', (
    tester,
  ) async {
    final validPath = writeValidCover('um');
    await _pumpMosaic(tester, [
      PlaylistCoverTile(category: MediaCategory.music, coverArtPath: validPath),
    ]);

    expect(find.byType(Image), findsOneWidget);
    expect(find.byType(Row), findsNothing);
    expect(
      tester.getSize(find.byType(Image)),
      Size.square(MediaCoverSize.lg.dimension),
    );
    expect(find.byIcon(LucideIcons.disc3), findsNothing);
    expect(find.byIcon(LucideIcons.listMusic), findsNothing);

    await _pumpMosaic(tester, const [
      PlaylistCoverTile(category: MediaCategory.podcast),
    ]);
    expect(find.byType(Image), findsNothing);
    expect(find.byType(Row), findsNothing);
    expect(find.byIcon(LucideIcons.mic), findsOneWidget);
  });

  testWidgets('2 e 3 capas montam grade 2x2 com células vazias', (
    tester,
  ) async {
    final p1 = writeValidCover('a');
    final p2 = writeValidCover('b');

    await _pumpMosaic(tester, [
      PlaylistCoverTile(category: MediaCategory.music, coverArtPath: p1),
      PlaylistCoverTile(category: MediaCategory.podcast, coverArtPath: p2),
    ]);
    expect(find.byType(Image), findsNWidgets(2));
    expect(find.byType(Row), findsNWidgets(2));

    await _pumpMosaic(tester, [
      PlaylistCoverTile(category: MediaCategory.music, coverArtPath: p1),
      PlaylistCoverTile(category: MediaCategory.music, coverArtPath: p2),
      const PlaylistCoverTile(category: MediaCategory.podcast),
    ]);
    expect(find.byType(Image), findsNWidgets(2));
    expect(find.byIcon(LucideIcons.mic), findsOneWidget);
  });

  testWidgets('4 e 5+ capas usam apenas as 4 primeiras em grade 2x2', (
    tester,
  ) async {
    final paths = [for (var i = 0; i < 5; i++) writeValidCover('c$i')];
    await _pumpMosaic(tester, [
      for (final path in paths)
        PlaylistCoverTile(category: MediaCategory.music, coverArtPath: path),
    ]);

    expect(find.byType(Image), findsNWidgets(4));
    expect(find.byIcon(LucideIcons.listMusic), findsNothing);
  });

  testWidgets('erro ao carregar arquivo local cai no ícone da categoria', (
    tester,
  ) async {
    final broken = File('${coverDirectory.path}/broken.png')
      ..writeAsStringSync('não é png');
    final valid = writeValidCover('ok');

    await _pumpMosaic(tester, [
      PlaylistCoverTile(category: MediaCategory.music, coverArtPath: valid),
      PlaylistCoverTile(
        category: MediaCategory.podcast,
        coverArtPath: broken.path,
      ),
    ]);

    expect(find.byType(RawImage), findsOneWidget);
    expect(find.byIcon(LucideIcons.disc3), findsNothing);
    expect(find.byIcon(LucideIcons.mic), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('renderiza sem erros nos temas escuro e claro', (tester) async {
    final valid = writeValidCover('theme');
    for (final brightness in Brightness.values) {
      await _pumpMosaic(tester, [
        PlaylistCoverTile(category: MediaCategory.music, coverArtPath: valid),
        const PlaylistCoverTile(category: MediaCategory.podcast),
      ], brightness: brightness);
      expect(tester.takeException(), isNull);
    }
  });
}
