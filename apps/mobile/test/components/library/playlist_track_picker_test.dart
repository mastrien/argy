import 'dart:async';

import 'package:argy/components/library/playlist_track_picker_page.dart';
import 'package:argy/components/smoothui/smooth_button.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/in_memory_library_ports.dart';
import '../../support/playlist_picker_rig.dart';

class _UnreadableLibrary extends InMemoryMediaLibrary {
  @override
  Future<List<MediaItem>> listMediaItems(MediaLibraryFilter filter) async =>
      throw const ArgyPersistenceError('banco corrompido');
}

void main() {
  testWidgets('adiciona várias de uma vez, na ordem em que foram marcadas', (
    tester,
  ) async {
    final library = await openTrackPicker(tester);
    expect(find.text('Adicionar a Favoritas'), findsOneWidget);

    await tapAndSettle(tester, pickerTrack('c'));
    expect(find.text('Adicionar 1 faixa'), findsOneWidget);
    await tapAndSettle(tester, pickerTrack('a'));
    await tapAndSettle(tester, find.text('Adicionar 2 faixas'));

    expect(find.byType(PlaylistTrackPickerPage), findsNothing);
    expect(library.tracksByPlaylist['f'], ['c', 'a']);
    expect(
      tester.getTopLeft(find.text('Cais')).dy,
      lessThan(tester.getTopLeft(find.text('Alegria')).dy),
    );
    await tapAndSettle(tester, find.byTooltip('Voltar às playlists'));
    expect(find.text('2 faixas'), findsOneWidget);
  });

  testWidgets('sem nada marcado não dá para confirmar; desmarcar zera', (
    tester,
  ) async {
    final library = await openTrackPicker(tester);

    await tapAndSettle(tester, find.text('Adicionar'));
    expect(find.byType(PlaylistTrackPickerPage), findsOneWidget);
    await tapAndSettle(tester, pickerTrack('a'));
    await tapAndSettle(tester, pickerTrack('a'));
    await tapAndSettle(tester, find.text('Adicionar'));

    expect(find.byType(PlaylistTrackPickerPage), findsOneWidget);
    expect(library.tracksByPlaylist['f'], isEmpty);
  });

  testWidgets('voltar descarta a seleção', (tester) async {
    final library = await openTrackPicker(tester);
    await tapAndSettle(tester, pickerTrack('a'));

    await tapAndSettle(tester, find.byType(BackButton));

    expect(find.text('Adicionar músicas'), findsOneWidget);
    expect(library.tracksByPlaylist['f'], isEmpty);
  });

  testWidgets('faixa que já está na playlist fica marcada e travada', (
    tester,
  ) async {
    final library = await openTrackPicker(tester, alreadyAdded: ['b']);

    expect(pickerTile(tester, 'b').value, isTrue);
    expect(pickerTile(tester, 'b').onChanged, isNull);
    expect(find.text('Já está na playlist'), findsOneWidget);
    await tapAndSettle(tester, find.text('Selecionar todas'));
    await tapAndSettle(tester, find.text('Adicionar 3 faixas'));

    expect(library.tracksByPlaylist['f'], ['b', 'a', 'c', 'p']);
  });

  testWidgets('a seleção se mantém ao buscar e ao trocar o filtro', (
    tester,
  ) async {
    final library = await openTrackPicker(tester);
    await tapAndSettle(tester, pickerTrack('b'));

    await tester.enterText(find.byType(TextField), 'cai');
    await tester.pumpAndSettle();
    expect(pickerTrack('b'), findsNothing);
    await tapAndSettle(tester, pickerTrack('c'));
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    await tapAndSettle(tester, find.text('Podcasts'));
    expect(pickerTrack('a'), findsNothing);
    await tapAndSettle(tester, pickerTrack('p'));
    await tapAndSettle(tester, find.text('Tudo'));

    expect(pickerTile(tester, 'b').value, isTrue);
    await tapAndSettle(tester, find.text('Adicionar 3 faixas'));
    expect(library.tracksByPlaylist['f'], ['b', 'c', 'p']);
  });

  testWidgets('selecionar e desmarcar todas agem só no que está visível', (
    tester,
  ) async {
    await openTrackPicker(tester);
    await tapAndSettle(tester, pickerTrack('p'));
    await tapAndSettle(tester, find.text('Músicas'));

    await tapAndSettle(tester, find.text('Selecionar todas'));
    expect(find.text('Adicionar 4 faixas'), findsOneWidget);
    await tapAndSettle(tester, find.text('Desmarcar todas'));

    expect(find.text('Adicionar 1 faixa'), findsOneWidget);
    await tapAndSettle(tester, find.text('Podcasts'));
    expect(pickerTile(tester, 'p').value, isTrue);
  });

  testWidgets('busca sem resultado desliga o selecionar todas', (tester) async {
    await openTrackPicker(tester);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();

    expect(find.text('Nenhum resultado para a busca.'), findsOneWidget);
    final button = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Selecionar todas'),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('biblioteca vazia é explicada', (tester) async {
    await openTrackPicker(tester, source: InMemoryMediaLibrary());

    expect(find.text('Sua biblioteca está vazia.'), findsOneWidget);
  });

  testWidgets('falha ao listar a biblioteca aparece na tela', (tester) async {
    await openTrackPicker(tester, source: _UnreadableLibrary());

    expect(find.text('banco corrompido'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('o botão da playlist avisa que está gravando', (tester) async {
    final library = await openTrackPicker(tester);
    final gate = library.bulkAddGate = Completer<void>();
    await tapAndSettle(tester, pickerTrack('a'));

    await tester.tap(find.text('Adicionar 1 faixa'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    SmoothButton addButton() => tester.widget<SmoothButton>(
      find.widgetWithText(SmoothButton, 'Adicionar músicas'),
    );
    expect(addButton().isLoading, isTrue);

    gate.complete();
    await tester.pumpAndSettle();
    expect(addButton().isLoading, isFalse);
    expect(library.tracksByPlaylist['f'], ['a']);
  });

  testWidgets('falha ao gravar aparece na playlist', (tester) async {
    final library = await openTrackPicker(tester);
    await tapAndSettle(tester, pickerTrack('a'));
    library.failsOnWrite = true;

    await tapAndSettle(tester, find.text('Adicionar 1 faixa'));

    expect(find.text('banco indisponível'), findsOneWidget);
    expect(library.tracksByPlaylist['f'], isEmpty);
  });
}
