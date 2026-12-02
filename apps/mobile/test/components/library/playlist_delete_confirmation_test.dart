import 'package:argy/components/library/playlists_section.dart';
import 'package:argy/components/player/playback_controller.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/in_memory_library_ports.dart';
import '../../support/pump_with_argy_theme.dart';
import '../../support/test_playback.dart';

PlaybackController _playback(InMemoryMediaLibrary library) {
  final rig = buildTestPlayback(library);
  addTearDown(rig.controller.dispose);
  return rig.controller;
}

Future<InMemoryMediaLibrary> _pumpWithPlaylist(
  WidgetTester tester, {
  List<String> trackIds = const [],
}) async {
  final library = InMemoryMediaLibrary([
    sampleMediaItem('a', title: 'Alegria'),
    sampleMediaItem('b', title: 'Brisa'),
  ]);
  await library.createPlaylist('p', 'Favoritas', 1);
  if (trackIds.isNotEmpty) {
    await library.addTracksToPlaylist('p', trackIds);
  }
  await tester.pumpWidget(const SizedBox());
  await pumpWithArgyTheme(
    tester,
    PlaylistsSection(
      playlists: library,
      library: library,
      playback: _playback(library),
    ),
  );
  await tester.pumpAndSettle();
  return library;
}

void main() {
  testWidgets(
    'cancelar no primeiro diálogo preserva playlist e não abre o 2º',
    (tester) async {
      final library = await _pumpWithPlaylist(tester, trackIds: ['a']);

      await tester.tap(find.byTooltip('Excluir Favoritas'));
      await tester.pumpAndSettle();

      expect(find.text('Excluir playlist?'), findsOneWidget);
      expect(
        find.textContaining('As músicas continuam salvas na sua biblioteca.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(find.text('Confirmar exclusão definitiva'), findsNothing);
      expect(find.text('Favoritas'), findsOneWidget);
      expect(library.playlists, hasLength(1));
    },
  );

  testWidgets('fechar o primeiro diálogo fora da caixa preserva a playlist', (
    tester,
  ) async {
    final library = await _pumpWithPlaylist(tester);

    await tester.tap(find.byTooltip('Excluir Favoritas'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    expect(find.text('Confirmar exclusão definitiva'), findsNothing);
    expect(find.text('Favoritas'), findsOneWidget);
    expect(library.playlists, hasLength(1));
  });

  testWidgets('cancelar no segundo diálogo preserva a playlist', (
    tester,
  ) async {
    final library = await _pumpWithPlaylist(tester, trackIds: ['a', 'b']);

    await tester.tap(find.byTooltip('Excluir Favoritas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();

    expect(find.text('Confirmar exclusão definitiva'), findsOneWidget);
    expect(find.textContaining('(2 faixas)'), findsOneWidget);

    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    expect(find.text('Favoritas'), findsOneWidget);
    expect(library.playlists, hasLength(1));
  });

  testWidgets('confirmar ambos os diálogos exclui a playlist', (tester) async {
    final library = await _pumpWithPlaylist(tester, trackIds: ['a']);

    await tester.tap(find.byTooltip('Excluir Favoritas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Excluir playlist'));
    await tester.pumpAndSettle();

    expect(find.text('Favoritas'), findsNothing);
    expect(library.playlists, isEmpty);
  });

  testWidgets('segundo diálogo mostra contagem correta para 0, 1 e N faixas', (
    tester,
  ) async {
    for (final (trackIds, expectedLabel) in const [
      (<String>[], '(vazia)'),
      (['a'], '(1 faixa)'),
      (['a', 'b'], '(2 faixas)'),
    ]) {
      await _pumpWithPlaylist(tester, trackIds: trackIds);
      await tester.tap(find.byTooltip('Excluir Favoritas'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();

      expect(find.textContaining(expectedLabel), findsOneWidget);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
    }
  });
}
