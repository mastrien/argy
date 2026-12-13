import 'package:argy/components/sync/peer_download_offer.dart';
import 'package:argy/components/library/media_item_tile.dart';
import 'package:argy/components/library/playlist_track_picker_page.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/entry_test_data.dart';
import '../../support/in_memory_library_ports.dart';
import '../../support/pump_with_argy_theme.dart';

void main() {
  Future<int> pumpTile(WidgetTester tester, MediaItem item) async {
    var played = 0;
    await pumpWithArgyTheme(
      tester,
      MediaItemTile(
        item: item,
        actions: MediaItemAction.values,
        onAction: (_) {},
        onTap: () => played++,
      ),
    );
    await tester.tap(find.text(item.title));
    await tester.pump();
    return played;
  }

  testWidgets('uma entrada sem áudio avisa em vez de tocar', (tester) async {
    final played = await pumpTile(tester, entryItem('cel'));

    expect(played, 0);
    expect(find.text(missingAudioHint), findsOneWidget);
    expect(find.textContaining(missingAudioLabel), findsWidgets);
    await tester.tap(find.byTooltip('Ações de Faixa cel'));
    await tester.pumpAndSettle();
    expect(find.text('Tocar em seguida'), findsNothing);
    expect(find.text('Adicionar ao fim da fila'), findsNothing);
    expect(find.text('Excluir'), findsOneWidget);
  });

  testWidgets('uma faixa com áudio toca e oferece a fila', (tester) async {
    final played = await pumpTile(tester, entryItem('a', filePath: '/a.mp3'));

    expect(played, 1);
    expect(find.textContaining(missingAudioLabel), findsNothing);
    await tester.tap(find.byTooltip('Ações de Faixa a'));
    await tester.pumpAndSettle();
    expect(find.text('Tocar em seguida'), findsOneWidget);
  });

  testWidgets('a exportação só oferece o que está no aparelho', (tester) async {
    final library = InMemoryMediaLibrary([
      entryItem('a', filePath: '/a.mp3'),
      entryItem('cel'),
    ]);
    for (final onlyWithAudio in [true, false]) {
      await pumpWithArgyTheme(
        tester,
        PlaylistTrackPickerPage(
          key: ValueKey(onlyWithAudio),
          library: library,
          title: 'Escolher',
          confirmLabelFor: (count) => '$count',
          onlyWithAudio: onlyWithAudio,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Faixa a'), findsOneWidget);
      expect(
        find.text('Faixa cel'),
        onlyWithAudio ? findsNothing : findsOneWidget,
      );
    }
  });
}
