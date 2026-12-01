import 'package:argy/components/library/playlist_track_picker_page.dart';
import 'package:argy/components/library/playlists_section.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/in_memory_library_ports.dart';
import '../../support/pump_with_argy_theme.dart';
import '../../support/test_playback.dart';

class _UnreadableLibrary extends InMemoryMediaLibrary {
  @override
  Future<List<MediaItem>> listMediaItems(MediaLibraryFilter filter) async =>
      throw const ArgyPersistenceError('banco corrompido');
}

InMemoryMediaLibrary _libraryWithTracks() => InMemoryMediaLibrary([
  sampleMediaItem('a', title: 'Alegria'),
  sampleMediaItem('b', title: 'Brisa'),
  sampleMediaItem('c', title: 'Cais'),
  sampleMediaItem('p', title: 'Papo', category: MediaCategory.podcast),
]);

/// Abre a playlist "Favoritas" e a tela de seleção.
Future<InMemoryMediaLibrary> _openPicker(
  WidgetTester tester, {
  InMemoryMediaLibrary? source,
  List<String> alreadyAdded = const [],
}) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final library = source ?? _libraryWithTracks();
  await library.createPlaylist('f', 'Favoritas', 1);
  await library.addTracksToPlaylist('f', alreadyAdded);
  final rig = buildTestPlayback(library);
  addTearDown(rig.controller.dispose);
  await pumpWithArgyTheme(
    tester,
    PlaylistsSection(
      playlists: library,
      library: library,
      playback: rig.controller,
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Favoritas'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Adicionar músicas'));
  await tester.pumpAndSettle();
  return library;
}

Finder _pick(String id) => find.byKey(ValueKey('pick-$id'));

CheckboxListTile _tile(WidgetTester tester, String id) =>
    tester.widget<CheckboxListTile>(_pick(id));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('adiciona várias de uma vez, na ordem em que foram marcadas', (
    tester,
  ) async {
    final library = await _openPicker(tester);
    expect(find.text('Adicionar a Favoritas'), findsOneWidget);

    await _tap(tester, _pick('c'));
    expect(find.text('Adicionar 1 faixa'), findsOneWidget);
    await _tap(tester, _pick('a'));
    await _tap(tester, find.text('Adicionar 2 faixas'));

    expect(find.byType(PlaylistTrackPickerPage), findsNothing);
    expect(library.tracksByPlaylist['f'], ['c', 'a']);
    expect(
      tester.getTopLeft(find.text('Cais')).dy,
      lessThan(tester.getTopLeft(find.text('Alegria')).dy),
    );
    await _tap(tester, find.byTooltip('Voltar às playlists'));
    expect(find.text('2 faixas'), findsOneWidget);
  });

  testWidgets('sem nada marcado não dá para confirmar; desmarcar zera', (
    tester,
  ) async {
    final library = await _openPicker(tester);

    await _tap(tester, find.text('Adicionar'));
    expect(find.byType(PlaylistTrackPickerPage), findsOneWidget);
    await _tap(tester, _pick('a'));
    await _tap(tester, _pick('a'));
    await _tap(tester, find.text('Adicionar'));

    expect(find.byType(PlaylistTrackPickerPage), findsOneWidget);
    expect(library.tracksByPlaylist['f'], isEmpty);
  });

  testWidgets('voltar descarta a seleção', (tester) async {
    final library = await _openPicker(tester);
    await _tap(tester, _pick('a'));

    await _tap(tester, find.byType(BackButton));

    expect(find.text('Adicionar músicas'), findsOneWidget);
    expect(library.tracksByPlaylist['f'], isEmpty);
  });

  testWidgets('faixa que já está na playlist fica marcada e travada', (
    tester,
  ) async {
    final library = await _openPicker(tester, alreadyAdded: ['b']);

    expect(_tile(tester, 'b').value, isTrue);
    expect(_tile(tester, 'b').onChanged, isNull);
    expect(find.text('Já está na playlist'), findsOneWidget);
    await _tap(tester, find.text('Selecionar todas'));
    await _tap(tester, find.text('Adicionar 3 faixas'));

    expect(library.tracksByPlaylist['f'], ['b', 'a', 'c', 'p']);
  });

  testWidgets('a seleção se mantém ao buscar e ao trocar o filtro', (
    tester,
  ) async {
    final library = await _openPicker(tester);
    await _tap(tester, _pick('b'));

    await tester.enterText(find.byType(TextField), 'cai');
    await tester.pumpAndSettle();
    expect(_pick('b'), findsNothing);
    await _tap(tester, _pick('c'));
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Podcasts'));
    expect(_pick('a'), findsNothing);
    await _tap(tester, _pick('p'));
    await _tap(tester, find.text('Tudo'));

    expect(_tile(tester, 'b').value, isTrue);
    await _tap(tester, find.text('Adicionar 3 faixas'));
    expect(library.tracksByPlaylist['f'], ['b', 'c', 'p']);
  });

  testWidgets('selecionar e desmarcar todas agem só no que está visível', (
    tester,
  ) async {
    await _openPicker(tester);
    await _tap(tester, _pick('p'));
    await _tap(tester, find.text('Músicas'));

    await _tap(tester, find.text('Selecionar todas'));
    expect(find.text('Adicionar 4 faixas'), findsOneWidget);
    await _tap(tester, find.text('Desmarcar todas'));

    expect(find.text('Adicionar 1 faixa'), findsOneWidget);
    await _tap(tester, find.text('Podcasts'));
    expect(_tile(tester, 'p').value, isTrue);
  });

  testWidgets('busca sem resultado desliga o selecionar todas', (tester) async {
    await _openPicker(tester);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();

    expect(find.text('Nenhum resultado para a busca.'), findsOneWidget);
    final button = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Selecionar todas'),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('biblioteca vazia é explicada', (tester) async {
    await _openPicker(tester, source: InMemoryMediaLibrary());

    expect(find.text('Sua biblioteca está vazia.'), findsOneWidget);
  });

  testWidgets('falha ao listar a biblioteca aparece na tela', (tester) async {
    await _openPicker(tester, source: _UnreadableLibrary());

    expect(find.text('banco corrompido'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('cabe num celular estreito com o teclado aberto', (tester) async {
    final library = InMemoryMediaLibrary([
      sampleMediaItem(
        'a',
        title: 'Um título muito longo que não cabe numa linha estreita ' * 2,
        author: 'Um autor também bastante comprido ' * 2,
      ),
    ]);
    await _openPicker(tester, source: library);
    tester.view.physicalSize = const Size(320, 640);
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    addTearDown(tester.view.resetViewInsets);

    await tester.pumpAndSettle();

    // Um estouro de layout faria o teste falhar sozinho.
    expect(_pick('a'), findsOneWidget);
    expect(find.text('Adicionar').hitTestable(), findsOneWidget);
  });

  testWidgets('falha ao gravar aparece na playlist', (tester) async {
    final library = await _openPicker(tester);
    await _tap(tester, _pick('a'));
    library.failsOnWrite = true;

    await _tap(tester, find.text('Adicionar 1 faixa'));

    expect(find.text('banco indisponível'), findsOneWidget);
    expect(library.tracksByPlaylist['f'], isEmpty);
  });
}
