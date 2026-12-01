import 'dart:async';

import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/media/audio_output_format.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/package/music_package_manifest.dart';
import 'package:argy/services/download_cancel_token.dart';
import 'package:argy/services/music_package_importer.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_audio_file_store.dart';
import '../support/fake_music_package_ports.dart';
import '../support/in_memory_download_workspace.dart';
import '../support/in_memory_library_ports.dart';
import '../support/package_test_data.dart';

void main() {
  late FakeAudioFileStore store;
  late InMemoryDownloadWorkspace workspace;
  late InMemoryMediaLibrary library;
  late InMemoryAppSettings settings;
  late FakeMusicPackageContents contents;
  var counter = 0;

  MusicPackageImporter build(List<PackageTrack> tracks) {
    contents = FakeMusicPackageContents(
      packageManifest(tracks),
      store: store,
      workspace: workspace,
    );
    return MusicPackageImporter(
      reader: FakeMusicPackageReader(contents),
      library: library,
      settings: settings,
      files: store,
      workspace: workspace,
      newId: (prefix) => '$prefix-${++counter}',
    );
  }

  setUp(() {
    store = FakeAudioFileStore();
    workspace = InMemoryDownloadWorkspace();
    library = InMemoryMediaLibrary();
    settings = InMemoryAppSettings();
    settings.stored = settings.stored.copyWith(outputDirectory: '/music/Argy');
    counter = 0;
  });

  Future<PackageImportResult> run(
    MusicPackageImporter importer,
    Set<String> ids, {
    DownloadCancelToken? token,
    List<(int, int)>? progress,
  }) async {
    final preview = await importer.inspect('/cache/pacote.zip');
    return importer.import(
      preview,
      ids,
      cancelToken: token ?? DownloadCancelToken(),
      onProgress: progress == null ? null : (d, t) => progress.add((d, t)),
    );
  }

  group('inspect', () {
    test('lista as faixas com o tamanho e marca as que já existem', () async {
      library = InMemoryMediaLibrary([
        sampleMediaItem('x', title: 'Mesma', author: 'Fulano'),
        sampleMediaItem('y', title: 'Outra', author: 'Beltrano'),
      ]);
      final importer = build([
        packageTrack('a', title: 'mesma', author: 'FULANO'),
        packageTrack('b', title: 'Nova', author: 'Ninguém'),
        packageTrack('c', sourceUrl: 'https://example.com/y', title: 'Zzz'),
        packageTrack(
          'd',
          title: 'Mesma',
          author: 'Fulano',
          durationSeconds: 900,
        ),
        packageTrack('f', title: 'Mesma', author: 'Outro Autor'),
        packageTrack(
          'e',
          title: 'Mesma',
          author: 'Fulano',
          durationSeconds: 201,
        ),
      ]);

      final preview = await importer.inspect('/cache/pacote.zip');

      expect(preview.tracks.map((t) => (t.track.id, t.alreadyInLibrary)), [
        ('a', true),
        ('b', false),
        ('c', true),
        ('d', false),
        ('f', false),
        ('e', true),
      ]);
      expect(preview.tracks.first.audioBytes, 'audio/a.mp3'.length);
    });

    test('mesma URL com origem diferente não é duplicata', () async {
      library = InMemoryMediaLibrary([sampleMediaItem('x', title: 'Q')]);
      final importer = build([
        packageTrack('a', title: 'Outro', sourceUrl: 'https://example.com/x'),
      ]);
      final item = library.items.single;
      expect(item.sourceProvider, packageTrack('a').sourceProvider);

      final preview = await importer.inspect('/cache/p.zip');

      expect(preview.tracks.single.alreadyInLibrary, isTrue);
    });

    test('URL vazia no pacote nunca conta como mesma origem', () async {
      library = InMemoryMediaLibrary([
        sampleMediaItem('x', title: 'Diferente').copyWithSourceUrl(''),
      ]);
      final importer = build([packageTrack('a', title: 'Nova')]);

      final preview = await importer.inspect('/cache/p.zip');

      expect(preview.tracks.single.alreadyInLibrary, isFalse);
    });

    test('pacote inválido propaga o erro', () async {
      final importer = MusicPackageImporter(
        reader: FakeMusicPackageReader(
          FakeMusicPackageContents(
            packageManifest([]),
            store: store,
            workspace: workspace,
          ),
        )..error = const ArgyInvalidInputError('não é zip'),
        library: library,
        settings: settings,
        files: store,
        workspace: workspace,
        newId: (p) => p,
      );

      await expectLater(
        importer.inspect('/x.zip'),
        throwsA(isA<ArgyInvalidInputError>()),
      );
    });
  });

  group('import', () {
    test('grava só as faixas escolhidas, com id novo e metadados', () async {
      final importer = build([
        packageTrack('a', title: 'Primeira', hasCover: true),
        packageTrack(
          'b',
          title: 'Segunda: ao vivo',
          format: AudioOutputFormat.flac,
          isCategoryManual: true,
          category: MediaCategory.podcast,
          createdAtEpochMs: 777,
        ),
        packageTrack('c', title: 'Terceira'),
      ]);
      final progress = <(int, int)>[];

      final result = await run(importer, {'a', 'b'}, progress: progress);

      expect(result.importedCount, 2);
      expect(result.failures, isEmpty);
      expect(result.wasCancelled, isFalse);
      expect(library.items.map((i) => i.id), ['media-1', 'media-2']);
      final first = library.items[0];
      expect(first.filePath, '/music/Argy/Primeira_media-1.mp3');
      expect(first.coverArtPath, '/covers/media-1.jpg');
      expect(first.category, MediaCategory.music);
      final second = library.items[1];
      expect(second.filePath, '/music/Argy/Segunda_ ao vivo_media-2.flac');
      expect(second.isCategoryManual, isTrue);
      expect(second.category, MediaCategory.podcast);
      expect(second.createdAtEpochMs, 777);
      expect(store.files.keys, containsAll([first.filePath, second.filePath]));
      expect(store.files.length, 2);
      expect(contents.extracted, [
        'audio/a.mp3',
        'covers/a.jpg',
        'audio/b.flac',
      ]);
      expect(progress, [(0, 2), (1, 2), (2, 2)]);
    });

    test('categoria automática segue a duração, não a do pacote', () async {
      final importer = build([
        packageTrack(
          'a',
          category: MediaCategory.podcast,
          durationSeconds: 100,
        ),
      ]);

      await run(importer, {'a'});

      expect(library.items.single.isCategoryManual, isFalse);
      expect(library.items.single.category, MediaCategory.music);
    });

    test(
      'o áudio passa por um arquivo escondido antes do nome final',
      () async {
        final importer = build([packageTrack('a', title: 'Faixa')]);

        await run(importer, {'a'});

        expect(
          store.operations,
          contains(
            'replace /music/Argy/.argy-import-Faixa_media-1.mp3 '
            '-> /music/Argy/Faixa_media-1.mp3',
          ),
        );
        expect(
          store.files.keys.any((p) => p.contains('.argy-import-')),
          isFalse,
        );
      },
    );

    test('recusa quando nada foi escolhido', () async {
      final importer = build([packageTrack('a')]);

      await expectLater(
        run(importer, {}),
        throwsA(isA<ArgyInvalidInputError>()),
      );
      await expectLater(
        run(importer, {'inexistente'}),
        throwsA(isA<ArgyInvalidInputError>()),
      );
      expect(library.items, isEmpty);
    });

    test('uma faixa que falha é pulada e as outras entram', () async {
      final importer = build([
        packageTrack('a', title: 'Boa 1'),
        packageTrack('b', title: 'Ruim'),
        packageTrack('c', title: 'Boa 2'),
      ]);
      contents.failures['audio/b.mp3'] = corruptedEntry;

      final result = await run(importer, {'a', 'b', 'c'});

      expect(result.importedCount, 2);
      expect(result.failures.single.title, 'Ruim');
      expect(result.failures.single.reason, corruptedEntry.message);
      expect(library.items.map((i) => i.title), ['Boa 1', 'Boa 2']);
      expect(store.files.length, 2);
      expect(store.files.keys.any((p) => p.contains('Ruim')), isFalse);
    });

    test(
      'falha ao gravar no banco apaga o áudio e a capa dessa faixa',
      () async {
        final importer = build([packageTrack('a', hasCover: true)]);
        library.failsOnInsert = true;

        final result = await run(importer, {'a'});

        expect(result.importedCount, 0);
        expect(result.failures, hasLength(1));
        expect(store.files, isEmpty);
        expect(
          workspace.files.keys.where((p) => p.startsWith('/covers')),
          isEmpty,
        );
      },
    );

    test('capa corrompida não impede a música', () async {
      final importer = build([packageTrack('a', hasCover: true)]);
      contents.failures['covers/a.jpg'] = corruptedEntry;

      final result = await run(importer, {'a'});

      expect(result.importedCount, 1);
      expect(library.items.single.coverArtPath, isNull);
      expect(workspace.stagingDirectories, isEmpty);
    });

    test('a pasta temporária da capa é sempre removida', () async {
      final importer = build([packageTrack('a', hasCover: true)]);

      await run(importer, {'a'});

      expect(workspace.stagingDirectories, isEmpty);
      expect(
        workspace.files.keys.where((p) => p.startsWith('/staging')),
        isEmpty,
      );
    });

    test('cancelar no meio desfaz tudo o que a operação criou', () async {
      library = InMemoryMediaLibrary([sampleMediaItem('antiga')]);
      store.files['/music/antiga.mp3'] = [1];
      final importer = build([
        packageTrack('a', hasCover: true),
        packageTrack('b'),
        packageTrack('c'),
      ]);
      final token = DownloadCancelToken();
      final gate = contents.gates['audio/c.mp3'] = Completer<void>();

      final pending = run(importer, {'a', 'b', 'c'}, token: token);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(library.items, hasLength(3));
      token.cancel();
      gate.complete();
      final result = await pending;

      expect(result.wasCancelled, isTrue);
      expect(result.importedCount, 0);
      expect(library.items.map((i) => i.id), ['antiga']);
      expect(store.files.keys, ['/music/antiga.mp3']);
      expect(
        workspace.files.keys.where((p) => p.startsWith('/covers')),
        isEmpty,
      );
    });

    test('cancelar antes de começar não grava nada', () async {
      final importer = build([packageTrack('a')]);
      final token = DownloadCancelToken()..cancel();

      final result = await run(importer, {'a'}, token: token);

      expect(result.wasCancelled, isTrue);
      expect(library.items, isEmpty);
      expect(contents.extracted, isEmpty);
    });

    test('falha numa faixa depois do cancelamento não vira "falha"', () async {
      final importer = build([packageTrack('a'), packageTrack('b')]);
      final token = DownloadCancelToken();
      contents.failures['audio/b.mp3'] = const DownloadCancelled('x');
      token.cancel();

      final result = await run(importer, {'a', 'b'}, token: token);

      expect(result.wasCancelled, isTrue);
      expect(result.failures, isEmpty);
    });

    test('cancelamento durante a extração apaga o arquivo escondido', () async {
      final importer = build([packageTrack('a')]);
      contents.failures['audio/a.mp3'] = const DownloadCancelled('x');

      final result = await run(importer, {'a'});

      expect(result.wasCancelled, isTrue);
      expect(store.files, isEmpty);
      expect(library.items, isEmpty);
    });

    test(
      'erro inesperado vira falha da faixa, não derruba a importação',
      () async {
        final importer = build([packageTrack('a'), packageTrack('b')]);
        contents.failures['audio/a.mp3'] = StateError('boom');

        final result = await run(importer, {'a', 'b'});

        expect(result.importedCount, 1);
        expect(result.failures.single.reason, contains('boom'));
      },
    );

    test('usa a pasta de saída configurada nos ajustes', () async {
      settings.stored = settings.stored.copyWith(
        outputDirectory: '/sd/Musicas/',
      );
      final importer = build([packageTrack('a', title: 'T')]);

      await run(importer, {'a'});

      expect(library.items.single.filePath, '/sd/Musicas/T_media-1.mp3');
    });
  });
}
