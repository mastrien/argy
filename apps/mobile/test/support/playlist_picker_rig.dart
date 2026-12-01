import 'package:argy/components/library/playlists_section.dart';
import 'package:argy/components/shell/argy_mobile_shell.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/navigation/mobile_navigation_section.dart';
import 'package:argy/domain/playback/mini_player_track.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'in_memory_library_ports.dart';
import 'pump_with_argy_theme.dart';
import 'test_playback.dart';

InMemoryMediaLibrary pickerLibrary() => InMemoryMediaLibrary([
  sampleMediaItem('a', title: 'Alegria'),
  sampleMediaItem('b', title: 'Brisa'),
  sampleMediaItem('c', title: 'Cais'),
  sampleMediaItem('p', title: 'Papo', category: MediaCategory.podcast),
]);

/// Abre a playlist "Favoritas" e a tela de seleção.
Future<InMemoryMediaLibrary> openTrackPicker(
  WidgetTester tester, {
  InMemoryMediaLibrary? source,
  List<String> alreadyAdded = const [],
  bool insideShell = false,
}) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final library = source ?? pickerLibrary();
  await library.createPlaylist('f', 'Favoritas', 1);
  await library.addTracksToPlaylist('f', alreadyAdded);
  final rig = buildTestPlayback(library);
  addTearDown(rig.controller.dispose);
  final section = PlaylistsSection(
    playlists: library,
    library: library,
    playback: rig.controller,
  );
  await pumpWithArgyTheme(tester, insideShell ? _framed(section) : section);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Favoritas'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Adicionar músicas'));
  await tester.pumpAndSettle();
  return library;
}

// Cabeçalho, mini player e barra inferior tiram quase 200 dp da seção.
Widget _framed(Widget section) => ArgyMobileShell(
  initialSection: MobileNavigationSection.playlists,
  track: const MiniPlayerTrack(
    title: 'Tocando',
    author: 'Autor',
    category: MediaCategory.music,
  ),
  sectionBuilder: (_, _) => section,
);

Finder pickerTrack(String id) => find.byKey(ValueKey('pick-$id'));

CheckboxListTile pickerTile(WidgetTester tester, String id) =>
    tester.widget<CheckboxListTile>(pickerTrack(id));

Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}
