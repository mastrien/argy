import 'dart:convert';
import 'dart:io';

import 'package:argy/components/media/media_cover_thumbnail.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../support/pump_with_argy_theme.dart';

const String _onePixelPngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4z8DwHwAFAAH/'
    'iZk9HQAAAABJRU5ErkJggg==';

Future<void> _pumpCover(WidgetTester tester, String? path) async {
  // A leitura do arquivo é I/O real, fora do relógio falso do teste.
  await tester.runAsync(() async {
    await pumpWithArgyTheme(
      tester,
      MediaCoverThumbnail(
        title: 'Episódio',
        category: MediaCategory.podcast,
        coverArtPath: path,
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 200));
  });
  await tester.pump();
}

void main() {
  late Directory coverDirectory;

  setUp(() => coverDirectory = Directory.systemTemp.createTempSync('argy'));
  tearDown(() => coverDirectory.deleteSync(recursive: true));

  testWidgets('sem capa mostra o ícone da categoria', (tester) async {
    for (final (category, icon) in [
      (MediaCategory.music, LucideIcons.disc3),
      (MediaCategory.podcast, LucideIcons.mic),
    ]) {
      await pumpWithArgyTheme(
        tester,
        MediaCoverThumbnail(title: 'Faixa', category: category),
      );

      expect(find.byIcon(icon), findsOneWidget);
    }
  });

  testWidgets('arquivo inexistente cai no ícone sem exceção', (tester) async {
    await _pumpCover(tester, '${coverDirectory.path}/ausente.jpg');

    expect(find.byIcon(LucideIcons.mic), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('arquivo corrompido cai no ícone', (tester) async {
    final corrupted = File('${coverDirectory.path}/ruim.png')
      ..writeAsStringSync('isto não é uma imagem');

    await _pumpCover(tester, corrupted.path);

    expect(find.byIcon(LucideIcons.mic), findsOneWidget);
  });

  testWidgets('arquivo válido exibe a imagem no lugar do ícone', (
    tester,
  ) async {
    final cover = File('${coverDirectory.path}/capa.png')
      ..writeAsBytesSync(base64Decode(_onePixelPngBase64));

    await _pumpCover(tester, cover.path);

    expect(find.byType(Image), findsOneWidget);
    expect(find.byIcon(LucideIcons.mic), findsNothing);
  });
}
