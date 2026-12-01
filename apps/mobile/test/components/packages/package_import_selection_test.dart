import 'package:argy/components/packages/package_import_selection_controller.dart';
import 'package:argy/components/packages/package_import_selection_page.dart';
import 'package:argy/components/theme/build_argy_theme.dart';
import 'package:argy/domain/appearance/argy_accent_color.dart';
import 'package:argy/domain/package/package_size_label.dart';
import 'package:argy/services/music_package_importer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/in_memory_library_ports.dart';
import '../../support/package_rig.dart';
import '../../support/package_test_data.dart';

List<PackageTrackPreview> _previews() => [
  PackageTrackPreview(
    track: packageTrack('a', title: 'Nova', author: 'Ana'),
    audioBytes: 3 * 1024 * 1024,
    alreadyInLibrary: false,
  ),
  PackageTrackPreview(
    track: packageTrack('b', title: 'Repetida'),
    audioBytes: 1024,
    alreadyInLibrary: true,
  ),
  PackageTrackPreview(
    track: packageTrack('c', title: 'Outra Nova'),
    audioBytes: 2048,
    alreadyInLibrary: false,
  ),
];

void main() {
  group('PackageImportSelectionController', () {
    test('começa só com o que ainda não está na biblioteca', () {
      final controller = PackageImportSelectionController(_previews());

      expect(controller.selectedIds, {'a', 'c'});
      expect(controller.selectedCount, 2);
      expect(controller.alreadyInLibraryCount, 1);
      expect(controller.areAllSelected, isFalse);
      expect(controller.selectedBytes, 3 * 1024 * 1024 + 2048);
    });

    test('marcar uma que já existe é decisão do usuário', () {
      final controller = PackageImportSelectionController(_previews())
        ..toggle(_previews()[1]);

      expect(controller.selectedIds, {'a', 'b', 'c'});
      expect(controller.areAllSelected, isTrue);
    });

    test('selecionar todas e desmarcar todas', () {
      final controller = PackageImportSelectionController(_previews())
        ..toggleAll();
      expect(controller.selectedIds, {'a', 'b', 'c'});

      controller.toggleAll();

      expect(controller.selectedIds, isEmpty);
      expect(controller.selectedBytes, 0);
    });

    test('a seleção devolvida não altera o controller', () {
      final controller = PackageImportSelectionController(_previews());

      expect(() => controller.selectedIds.add('x'), throwsUnsupportedError);
    });
  });

  test('texto do cabeçalho concorda no singular', () {
    expect(describePackageTrackCount(1), contains('1 faixa.'));
    expect(describePackageTrackCount(3), contains('3 faixas.'));
  });

  test('tamanhos legíveis', () {
    expect(formatPackageSizeLabel(512), '512 B');
    expect(formatPackageSizeLabel(2048), '2 KB');
    expect(formatPackageSizeLabel(5 * 1024 * 1024), '5.0 MB');
    expect(formatPackageSizeLabel(3 * 1024 * 1024 * 1024), '3.0 GB');
  });

  group('PackageImportSelectionPage', () {
    Future<List<Set<String>?>> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final results = <Set<String>?>[];
      final rig = PackageRig(
        [
          packageTrack('a', title: 'Nova', author: 'Ana'),
          packageTrack('b', title: 'Repetida', author: 'Bia'),
          packageTrack('c', title: 'Outra Nova', author: 'Cris'),
        ],
        library: [sampleMediaItem('x', title: 'Repetida', author: 'Bia')],
      );
      final preview = await tester.runAsync(
        () => rig.services.importer.inspect('/cache/p.zip'),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: buildArgyTheme(
            brightness: Brightness.dark,
            accent: ArgyAccentColor.pink,
          ),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => results.add(
                await Navigator.push<Set<String>>(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        PackageImportSelectionPage(preview: preview!),
                  ),
                ),
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      return results;
    }

    testWidgets('mostra título, autor, tamanho e o aviso de repetidas', (
      tester,
    ) async {
      await open(tester);

      expect(find.text('Nova'), findsOneWidget);
      expect(find.textContaining('Ana - 3:20 - 11 B'), findsOneWidget);
      expect(find.textContaining('Já na biblioteca'), findsOneWidget);
      expect(find.byKey(const ValueKey('already-in-library-note')), findsOne);
      expect(find.text('Importar 2 faixas'), findsOneWidget);
      final repeated = tester.widget<CheckboxListTile>(
        find.byKey(const ValueKey('import-b')),
      );
      expect(repeated.value, isFalse);
    });

    testWidgets('mostra o tamanho do que está marcado', (tester) async {
      await open(tester);

      expect(find.text('Ocupa 22 B'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('import-a')));
      await tester.pump();
      expect(find.text('Ocupa 11 B'), findsOneWidget);
    });

    testWidgets('confirmar devolve exatamente os ids marcados', (tester) async {
      final results = await open(tester);

      await tester.tap(find.byKey(const ValueKey('import-a')));
      await tester.pump();
      expect(find.text('Importar 1 faixa'), findsOneWidget);
      await tester.tap(find.text('Importar 1 faixa'));
      await tester.pumpAndSettle();

      expect(results, [
        {'c'},
      ]);
    });

    testWidgets('sem nenhuma marcada não dá para confirmar', (tester) async {
      final results = await open(tester);

      await tester.tap(find.text('Selecionar todas'));
      await tester.pump();
      await tester.tap(find.text('Desmarcar todas'));
      await tester.pump();
      await tester.tap(find.text('Importar'));
      await tester.pumpAndSettle();

      expect(results, isEmpty);
      expect(find.text('Importar pacote'), findsOneWidget);
    });

    testWidgets('cancelar a importação devolve null', (tester) async {
      final results = await open(tester);

      await tester.tap(find.text('Cancelar importação'));
      await tester.pumpAndSettle();

      expect(results, [null]);
    });

    testWidgets('a seta de voltar também cancela', (tester) async {
      final results = await open(tester);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      expect(results, [null]);
    });
  });
}
