import 'package:argy/components/library/media_library_section.dart';
import 'package:argy/components/library/playlists_section.dart';
import 'package:argy/components/sync/peer_download_scope.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/services/media_metadata_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/entry_test_data.dart';
import '../../support/fake_media_tools.dart';
import '../../support/fake_peer_download.dart';
import '../../support/pump_with_argy_theme.dart';
import '../../support/test_playback.dart';

void main() {
  late PeerDownloadRig rig;

  setUp(() async {
    rig = PeerDownloadRig();
    await rig.pair();
    rig.media.items.add(entryItem('a'));
    rig.computerHas(['a']);
  });

  Future<void> pump(WidgetTester tester, Widget section) async {
    await pumpWithArgyTheme(
      tester,
      PeerDownloadScope(downloader: rig.downloader, child: section),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a lista aberta relê a faixa baixada por outra tela', (
    tester,
  ) async {
    final playback = buildTestPlayback(rig.media);
    addTearDown(playback.controller.dispose);
    await pump(
      tester,
      MediaLibrarySection(
        category: MediaCategory.music,
        library: rig.media,
        playlists: rig.media,
        playback: playback.controller,
        metadata: MediaMetadataEditor(
          library: rig.media,
          tools: FakeMediaTools(rig.workspace),
          files: rig.files,
        ),
      ),
    );
    expect(find.textContaining('Só no computador'), findsOneWidget);

    await rig.downloader.download('a');
    await tester.pumpAndSettle();

    expect(find.textContaining('Só no computador'), findsNothing);
  });

  testWidgets('a playlist aberta relê a faixa baixada por outra tela', (
    tester,
  ) async {
    await rig.media.createPlaylist('p', 'Favoritas', 1);
    await rig.media.addTrackToPlaylist('p', 'a');
    final playback = buildTestPlayback(rig.media);
    addTearDown(playback.controller.dispose);
    await pump(
      tester,
      PlaylistsSection(
        playlists: rig.media,
        library: rig.media,
        playback: playback.controller,
      ),
    );
    await tester.tap(find.text('Favoritas'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Só no computador'), findsOneWidget);

    await rig.downloader.download('a');
    await tester.pumpAndSettle();

    expect(find.textContaining('Só no computador'), findsNothing);
  });
}
