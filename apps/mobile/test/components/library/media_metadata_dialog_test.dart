import 'dart:async';

import 'package:argy/components/library/media_library_section.dart';
import 'package:argy/components/library/media_metadata_dialog.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/services/media_metadata_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_audio_file_store.dart';
import '../../support/fake_media_tools.dart';
import '../../support/in_memory_download_workspace.dart';
import '../../support/in_memory_library_ports.dart';
import '../../support/pump_with_argy_theme.dart';
import '../../support/test_playback.dart';

late InMemoryMediaLibrary _library;
late FakeMediaTools _tools;
late PlayerRig _rig;

Future<void> _openDialog(
  WidgetTester tester, {
  MediaCategory category = MediaCategory.music,
  int durationSeconds = 240,
  int playbackStartSeconds = 0,
  int? playbackEndSeconds,
}) async {
  _library = InMemoryMediaLibrary([
    sampleMediaItem(
      'a',
      title: 'Alegria',
      author: 'Banda Sol',
      category: category,
      durationSeconds: durationSeconds,
      playbackStartSeconds: playbackStartSeconds,
      playbackEndSeconds: playbackEndSeconds,
    ),
  ]);
  final files = FakeAudioFileStore()..files['/music/a.mp3'] = [1];
  _tools = FakeMediaTools(InMemoryDownloadWorkspace())
    ..onTagRewrite = (spec) => files.files[spec.outputAudioPath] = [2];
  _rig = buildTestPlayback(_library);
  addTearDown(_rig.controller.dispose);
  await pumpWithArgyTheme(
    tester,
    MediaLibrarySection(
      category: category,
      library: _library,
      playlists: _library,
      playback: _rig.controller,
      metadata: MediaMetadataEditor(
        library: _library,
        tools: _tools,
        files: files,
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Ações de Alegria'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Editar informações'));
  await tester.pumpAndSettle();
}

Finder _field(String label) => find.widgetWithText(TextField, label);

Future<void> _save(WidgetTester tester) async {
  await tester.tap(find.text('Salvar'));
  await tester.pumpAndSettle();
}

String _textOf(WidgetTester tester, String label) =>
    tester.widget<TextField>(_field(label)).controller!.text;

void main() {
  testWidgets('abre preenchido e salva na lista e no arquivo', (tester) async {
    await _openDialog(tester);
    expect(_textOf(tester, 'Título'), 'Alegria');
    expect(_textOf(tester, 'Autor'), 'Banda Sol');

    await tester.enterText(_field('Título'), ' Alvorada ');
    await tester.enterText(_field('Autor'), 'Banda Lua');
    await _save(tester);

    expect(find.byType(MediaMetadataDialog), findsNothing);
    expect(find.text('Alvorada'), findsOneWidget);
    expect(find.textContaining('Banda Lua'), findsOneWidget);
    expect(_tools.tagRewrites.single.title, 'Alvorada');
  });

  testWidgets('em podcast o campo e a busca falam em coleção', (tester) async {
    await _openDialog(tester, category: MediaCategory.podcast);

    expect(_textOf(tester, 'Coleção'), 'Banda Sol');
    expect(_field('Autor'), findsNothing);
    expect(find.text('Buscar por título ou coleção'), findsOneWidget);
  });

  testWidgets('a faixa na fila de reprodução recebe os dados novos', (
    tester,
  ) async {
    await _openDialog(tester);
    await _rig.controller.playTracks(_library.items);
    await tester.pumpAndSettle();

    await tester.enterText(_field('Título'), 'Alvorada');
    await _save(tester);

    expect(_rig.controller.currentTrack!.title, 'Alvorada');
  });

  testWidgets('um toque fora não descarta o que foi digitado', (tester) async {
    await _openDialog(tester);
    await tester.enterText(_field('Título'), 'Digitado');

    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    expect(_textOf(tester, 'Título'), 'Digitado');
  });

  testWidgets('título e autor têm tamanho máximo', (tester) async {
    await _openDialog(tester);

    await tester.enterText(_field('Título'), 'x' * 400);
    await tester.enterText(_field('Autor'), 'y' * 400);
    await tester.pump();

    // Valor literal: o teste não pode acompanhar a constante.
    expect(maxMetadataFieldLength, 300);
    expect(_textOf(tester, 'Título'), 'x' * 300);
    expect(_textOf(tester, 'Autor'), 'y' * 300);
  });

  testWidgets('cancelar não grava nada', (tester) async {
    await _openDialog(tester);
    await tester.enterText(_field('Título'), 'Outro');

    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    expect(_tools.tagRewrites, isEmpty);
    expect(find.text('Alegria'), findsOneWidget);
  });

  testWidgets('título vazio e falha da ferramenta mantêm o digitado', (
    tester,
  ) async {
    await _openDialog(tester);
    await tester.enterText(_field('Título'), '  ');
    await _save(tester);
    expect(find.text('O título não pode ficar vazio.'), findsOneWidget);
    expect(_tools.tagRewrites, isEmpty);

    _tools.tagRewriteError = toolFailure('Falha em runFfmpeg: sem espaço');
    await tester.enterText(_field('Título'), 'Novo');
    await _save(tester);

    expect(find.textContaining('sem espaço'), findsOneWidget);
    expect(find.text('O título não pode ficar vazio.'), findsNothing);
    expect(_textOf(tester, 'Título'), 'Novo');
    expect(_library.items.single.title, 'Alegria');
  });

  testWidgets('erro inesperado não prende o diálogo em salvando', (
    tester,
  ) async {
    await _openDialog(tester);
    _tools.tagRewriteError = StateError('inesperado');
    await tester.enterText(_field('Título'), 'Outro título');

    await _save(tester);

    expect(find.textContaining('Falha inesperada'), findsOneWidget);
    expect(find.text('Salvar'), findsOneWidget);
  });

  testWidgets('enquanto grava não fecha por voltar, fora ou botões', (
    tester,
  ) async {
    await _openDialog(tester);
    await tester.enterText(_field('Título'), 'Outro título');
    final gate = _tools.tagRewriteGate = Completer<void>();
    await tester.tap(find.text('Salvar'));
    await tester.pump();

    expect(find.text('Salvando...'), findsOneWidget);
    // A barra de progresso não para: avança quadros até a saída terminar.
    Future<void> expectStillSaving(String attempt) async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(MediaMetadataDialog), findsOneWidget, reason: attempt);
      expect(find.text('Salvando...'), findsOneWidget, reason: attempt);
      expect(find.text('Não foi possível salvar'), findsNothing);
    }

    await tester.binding.handlePopRoute();
    await expectStillSaving('voltar');
    await tester.tapAt(const Offset(5, 5));
    await expectStillSaving('tocar fora');
    await tester.tap(find.text('Cancelar'));
    await expectStillSaving('cancelar');
    await tester.tap(find.text('Salvando...'));
    await expectStillSaving('salvar de novo');

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.byType(MediaMetadataDialog), findsNothing);
    expect(_tools.tagRewrites, hasLength(1));
  });

  for (final (width, height, keyboard, textScale) in const [
    (800.0, 360.0, 200.0, 1.0),
    (320.0, 568.0, 260.0, 1.0),
    (320.0, 640.0, 280.0, 2.0),
  ]) {
    testWidgets('cabe em ${width}x$height com teclado, fonte $textScale', (
      tester,
    ) async {
      await _openDialog(tester);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, height);
      tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Salvar'));
      await tester.pumpAndSettle();

      expect(find.text('Salvar').hitTestable(), findsOneWidget);
    });
  }

  testWidgets('salva, preenche, limpa e valida padding sem chamar ffmpeg', (
    tester,
  ) async {
    await _openDialog(
      tester,
      durationSeconds: 240,
      playbackStartSeconds: 10,
      playbackEndSeconds: 202,
    );
    expect(_textOf(tester, 'Início'), '0:10');
    expect(_textOf(tester, 'Fim'), '3:22');

    await tester.enterText(_field('Início'), '3:30');
    await tester.enterText(_field('Fim'), '3:00');
    await _save(tester);
    expect(find.text('O fim deve ser maior que o início.'), findsOneWidget);
    expect(
      (_textOf(tester, 'Início'), _textOf(tester, 'Fim')),
      ('3:30', '3:00'),
    );

    await tester.enterText(_field('Início'), '15');
    await tester.enterText(_field('Fim'), '3:10');
    await _save(tester);
    expect(find.byType(MediaMetadataDialog), findsNothing);
    expect(_tools.tagRewrites, isEmpty);
    expect(
      (
        _library.items.single.playbackStartSeconds,
        _library.items.single.playbackEndSeconds,
      ),
      (15, 190),
    );
  });

  testWidgets('limpar campos de padding zera inicio e remove fim', (
    tester,
  ) async {
    await _openDialog(
      tester,
      durationSeconds: 240,
      playbackStartSeconds: 10,
      playbackEndSeconds: 202,
    );

    await tester.enterText(_field('Início'), '');
    await tester.enterText(_field('Fim'), '');
    await _save(tester);

    expect(
      (
        _library.items.single.playbackStartSeconds,
        _library.items.single.playbackEndSeconds,
      ),
      (0, null),
    );
  });
}
