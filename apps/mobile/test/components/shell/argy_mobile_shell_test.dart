import 'package:argy/components/shell/argy_mobile_shell.dart';
import 'package:argy/components/shell/mini_player_dock.dart';
import 'package:argy/components/theme/build_argy_theme.dart';
import 'package:argy/domain/appearance/argy_accent_color.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/navigation/mobile_navigation_section.dart';
import 'package:argy/domain/playback/mini_player_track.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const Size _smallPhone = Size(320, 480);

Future<void> _pumpShell(
  WidgetTester tester, {
  MiniPlayerTrack? track,
  VoidCallback? onTogglePlay,
  double textScale = 1,
}) async {
  tester.view.physicalSize = _smallPhone;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildArgyTheme(
        brightness: Brightness.dark,
        accent: ArgyAccentColor.pink,
      ),
      home: ArgyMobileShell(
        track: track,
        onTogglePlay: onTogglePlay,
        sectionBuilder: (context, section) => ListView.builder(
          itemCount: 100,
          itemBuilder: (context, index) =>
              SizedBox(height: 48, child: Text('${section.name} $index')),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('dock e navegação ficam fixos com lista longa em tela pequena', (
    tester,
  ) async {
    await _pumpShell(tester);
    final dockBefore = tester.getRect(find.byType(MiniPlayerDock));
    final navBefore = tester.getRect(find.byType(NavigationBar));

    await tester.scrollUntilVisible(
      find.text('downloads 99'),
      400,
      scrollable: find.byType(Scrollable).last,
      maxScrolls: 100,
    );
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await tester.pumpAndSettle();

    expect(tester.getRect(find.byType(MiniPlayerDock)), dockBefore);
    expect(tester.getRect(find.byType(NavigationBar)), navBefore);
    expect(navBefore.bottom, _smallPhone.height);
    expect(dockBefore.bottom, navBefore.top);
    expect(
      tester.getRect(find.text('downloads 99')).bottom,
      lessThanOrEqualTo(dockBefore.top),
    );
  });

  testWidgets('fonte do sistema em 2x não estoura o layout', (tester) async {
    await _pumpShell(tester, textScale: 2);

    expect(tester.takeException(), isNull);
    expect(
      tester.getRect(find.byType(NavigationBar)).bottom,
      _smallPhone.height,
    );
  });

  testWidgets('rótulos da navegação limitam a escala da fonte em 1,1', (
    tester,
  ) async {
    await _pumpShell(tester, textScale: 2);
    double scaledBy(Finder finder) =>
        MediaQuery.textScalerOf(tester.element(finder)).scale(100);
    final navLabel = find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text('Downloads'),
    );

    expect(scaledBy(navLabel), closeTo(110, 0.001));
    expect(scaledBy(find.text('Nenhum áudio em reprodução')), 200);
  });

  testWidgets('navegação troca a seção exibida', (tester) async {
    await _pumpShell(tester);

    await tester.tap(find.text('Ajustes'));
    await tester.pumpAndSettle();

    expect(find.text('Configurações'), findsOneWidget);
    expect(find.text('settings 0'), findsOneWidget);
    expect(find.text('downloads 0'), findsNothing);
  });

  testWidgets('trocar de seção recomeça a rolagem no topo', (tester) async {
    await _pumpShell(tester);
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip(MobileNavigationSection.music.title));
    await tester.pumpAndSettle();

    expect(find.text('music 0'), findsOneWidget);
  });

  testWidgets('dock sem faixa fica com o play desabilitado', (tester) async {
    var toggles = 0;
    await _pumpShell(tester, onTogglePlay: () => toggles++);

    await tester.tap(find.bySemanticsLabel('Retomar reprodução'));

    expect(find.text('Nenhum áudio em reprodução'), findsOneWidget);
    expect(toggles, 0);
  });

  testWidgets('dock com faixa mostra os dados e alterna a reprodução', (
    tester,
  ) async {
    var toggles = 0;
    await _pumpShell(
      tester,
      onTogglePlay: () => toggles++,
      track: const MiniPlayerTrack(
        title: 'Um título muito longo que precisa ser cortado na tela',
        author: 'Autora',
        category: MediaCategory.music,
        isPlaying: true,
      ),
    );

    await tester.tap(find.bySemanticsLabel('Pausar reprodução'));

    expect(find.text('Autora'), findsOneWidget);
    expect(toggles, 1);
    expect(tester.takeException(), isNull);
  });
}
