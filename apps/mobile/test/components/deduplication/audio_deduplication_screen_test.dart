import 'dart:async';

import 'package:argy/components/deduplication/audio_deduplication_screen.dart';
import 'package:argy/domain/media/audio_output_format.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:argy/services/audio_deduplication_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_audio_file_store.dart';
import '../../support/fake_media_tools.dart';
import '../../support/in_memory_download_workspace.dart';
import '../../support/in_memory_library_ports.dart';
import '../../support/pump_with_argy_theme.dart';

MediaItem _item(String id, String hash, int createdAtEpochMs) => MediaItem(
  id: id,
  title: 'Música $id',
  author: 'Autor',
  sourceUrl: 'https://youtu.be/$id',
  sourceProvider: MediaSourceProvider.youtube,
  durationSeconds: 180,
  category: MediaCategory.music,
  isCategoryManual: false,
  audioFormat: AudioOutputFormat.mp3,
  bitrateKbps: 320,
  filePath: '/music/$id.mp3',
  audioHash: hash,
  lastPositionSeconds: 0,
  createdAtEpochMs: createdAtEpochMs,
);

class _ScreenRig {
  _ScreenRig([Iterable<MediaItem> items = const []])
    : library = InMemoryMediaLibrary(items) {
    service = AudioDeduplicationService(
      library: library,
      playlists: library,
      tools: tools,
      files: files,
      workspace: workspace,
    );
  }

  final InMemoryMediaLibrary library;
  final FakeAudioFileStore files = FakeAudioFileStore();
  final InMemoryDownloadWorkspace workspace = InMemoryDownloadWorkspace();
  late final FakeMediaTools tools = FakeMediaTools(workspace);
  late final AudioDeduplicationService service;
}

void main() {
  testWidgets('varredura sem duplicatas exibe aviso de sucesso', (
    tester,
  ) async {
    final rig = _ScreenRig([_item('a', 'a' * 64, 1)]);
    rig.files.files['/music/a.mp3'] = List.filled(100, 1);

    await pumpWithArgyTheme(
      tester,
      AudioDeduplicationScreen(deduplication: rig.service),
    );
    await tester.tap(find.text('Verificar duplicatas'));
    await tester.pumpAndSettle();

    expect(
      find.text('Nenhuma duplicata encontrada (1 faixas verificadas)'),
      findsOneWidget,
    );
  });

  testWidgets('permite escolher cópia mantida, confirma e remove duplicata', (
    tester,
  ) async {
    final hash = 'b' * 64;
    final rig = _ScreenRig([
      _item('antiga', hash, 10),
      _item('nova', hash, 20),
    ]);
    rig.files.files['/music/antiga.mp3'] = List.filled(1024, 1);
    rig.files.files['/music/nova.mp3'] = List.filled(2048, 2);

    await pumpWithArgyTheme(
      tester,
      AudioDeduplicationScreen(deduplication: rig.service),
    );
    await tester.tap(find.text('Verificar duplicatas'));
    await tester.pumpAndSettle();

    expect(find.text('1 grupo de áudios duplicados'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('dedup-option-nova')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Remover duplicatas (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Remover músicas duplicadas?'), findsOneWidget);

    await tester.tap(find.text('Confirmar remoção'));
    await tester.pumpAndSettle();

    expect(find.text('1 cópia duplicada removida (1 KB)'), findsOneWidget);
    expect(rig.library.items.map((item) => item.id), ['nova']);
    expect(rig.files.files.containsKey('/music/antiga.mp3'), isFalse);
  });

  testWidgets('permite cancelar varredura em andamento', (tester) async {
    final rig = _ScreenRig([
      MediaItem(
        id: 'sem-hash',
        title: 'Antiga',
        author: 'Autor',
        sourceUrl: 'https://youtu.be/1',
        sourceProvider: MediaSourceProvider.youtube,
        durationSeconds: 180,
        category: MediaCategory.music,
        isCategoryManual: false,
        audioFormat: AudioOutputFormat.mp3,
        bitrateKbps: 320,
        filePath: '/music/sem-hash.mp3',
        lastPositionSeconds: 0,
        createdAtEpochMs: 1,
      ),
    ]);
    rig.files.files['/music/sem-hash.mp3'] = [1];
    final gate = rig.tools.audioHashGate = Completer<void>();

    await pumpWithArgyTheme(
      tester,
      AudioDeduplicationScreen(deduplication: rig.service),
    );
    await tester.tap(find.text('Verificar duplicatas'));
    await tester.pump();

    expect(find.byKey(const ValueKey('dedup-progress')), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    gate.complete();
    await tester.pumpAndSettle();

    expect(find.text('Verificação cancelada'), findsOneWidget);
  });
}
