import 'package:argy/components/library/media_item_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/in_memory_library_ports.dart';
import '../../support/pump_with_argy_theme.dart';

void main() {
  testWidgets(
    'botao de opcoes cobre toda a borda direita e cantos do item sem vao',
    (tester) async {
      var tapCount = 0;
      await pumpWithArgyTheme(
        tester,
        MediaItemTile(
          item: sampleMediaItem('1', title: 'Faixa Teste'),
          actions: const [MediaItemAction.playNext, MediaItemAction.delete],
          onAction: (_) {},
          onTap: () => tapCount += 1,
        ),
      );

      final tileRect = tester.getRect(find.byType(MediaItemTile));
      final listTileRect = tester.getRect(find.byType(ListTile));
      final menuRect = tester.getRect(find.byTooltip('Ações de Faixa Teste'));

      expect(menuRect.right, tileRect.right);
      expect(menuRect.top, tileRect.top);
      expect(menuRect.bottom, tileRect.bottom);
      expect(listTileRect.right, menuRect.left);
      expect(tapCount, 0);
    },
  );

  testWidgets(
    'toques nas bordas e cantos do botao abrem o menu sem disparar play',
    (tester) async {
      var tapCount = 0;
      final selected = <MediaItemAction>[];
      await pumpWithArgyTheme(
        tester,
        MediaItemTile(
          item: sampleMediaItem('1', title: 'Faixa Teste'),
          actions: const [MediaItemAction.playNext, MediaItemAction.delete],
          onAction: selected.add,
          onTap: () => tapCount += 1,
        ),
      );

      final tileRect = tester.getRect(find.byType(MediaItemTile));
      final menuRect = tester.getRect(find.byTooltip('Ações de Faixa Teste'));
      final probePoints = <Offset>[
        Offset(tileRect.right - 1, tileRect.center.dy),
        Offset(tileRect.right - 1, tileRect.top + 1),
        Offset(tileRect.right - 1, tileRect.bottom - 1),
        Offset(menuRect.left + 2, tileRect.center.dy),
      ];

      for (final point in probePoints) {
        await tester.tapAt(point);
        await tester.pumpAndSettle();
        expect(find.text('Tocar em seguida'), findsOneWidget);
        expect(tapCount, 0);
        Navigator.of(tester.element(find.text('Tocar em seguida'))).pop();
        await tester.pumpAndSettle();
      }

      await tester.tapAt(Offset(tileRect.right - 1, tileRect.center.dy));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tocar em seguida'));
      await tester.pumpAndSettle();

      expect(selected, [MediaItemAction.playNext]);
      expect(tapCount, 0);
    },
  );

  testWidgets('tocar no corpo do item dispara onTap sem abrir menu', (
    tester,
  ) async {
    var tapCount = 0;
    final selected = <MediaItemAction>[];
    await pumpWithArgyTheme(
      tester,
      MediaItemTile(
        item: sampleMediaItem('1', title: 'Faixa Teste'),
        actions: const [MediaItemAction.playNext],
        onAction: selected.add,
        onTap: () => tapCount += 1,
      ),
    );

    await tester.tap(find.text('Faixa Teste'));
    await tester.pumpAndSettle();

    expect(tapCount, 1);
    expect(selected, isEmpty);
    expect(find.text('Tocar em seguida'), findsNothing);
  });

  testWidgets(
    'mantem botao alinhado a direita sem overflow em tela estreita com zoom',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await pumpWithArgyTheme(
        tester,
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2.0)),
            child: MediaItemTile(
              item: sampleMediaItem(
                '1',
                title: 'Titulo muito longo que precisa cortar com reticencias',
                author: 'Artista com nome extenso',
              ),
              actions: const [MediaItemAction.playNext],
              onAction: (_) {},
              onTap: () {},
            ),
          ),
        ),
      );

      final tileRect = tester.getRect(find.byType(MediaItemTile));
      final listTileRect = tester.getRect(find.byType(ListTile));
      final menuRect = tester.getRect(
        find.byTooltip(
          'Ações de Titulo muito longo que precisa cortar com reticencias',
        ),
      );

      expect(tester.takeException(), isNull);
      expect(menuRect.right, tileRect.right);
      expect(listTileRect.right, lessThanOrEqualTo(menuRect.left));
    },
  );
}
