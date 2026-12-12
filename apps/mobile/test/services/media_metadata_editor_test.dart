import 'dart:async';

import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:argy/domain/media/media_metadata_edit.dart';
import 'package:argy/services/media_metadata_editor.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/entry_test_data.dart';
import '../support/fake_audio_file_store.dart';
import '../support/fake_media_tools.dart';
import '../support/in_memory_download_workspace.dart';
import '../support/in_memory_library_ports.dart';

const String _path = '/music/a.mp3';
const String _temp = '/music/.argy-retag-a.mp3';
const List<int> _original = [1, 1, 1];
const List<int> _rewritten = [2, 2, 2, 2];

void main() {
  late InMemoryMediaLibrary library;
  late FakeMediaTools tools;
  late FakeAudioFileStore files;
  late MediaMetadataEditor editor;
  late MediaItem item;

  setUp(() {
    item = sampleMediaItem('a', title: 'Antigo', author: 'Autor antigo');
    library = InMemoryMediaLibrary([item]);
    files = FakeAudioFileStore()..files[_path] = _original;
    tools = FakeMediaTools(InMemoryDownloadWorkspace())
      ..onTagRewrite = (spec) {
        files.files[spec.outputAudioPath] = _rewritten;
      };
    editor = MediaMetadataEditor(library: library, tools: tools, files: files);
  });

  Future<MediaItem> apply() =>
      editor.apply(item, MediaMetadataEdit(title: 'Novo', author: 'Coleção X'));

  void expectUntouched() {
    expect(files.files[_path], _original);
    expect(files.files.keys, [_path]);
    expect(library.items.single.title, 'Antigo');
  }

  test('uma entrada sem áudio muda só no banco', () async {
    library = InMemoryMediaLibrary([entryItem('cel')]);
    editor = MediaMetadataEditor(library: library, tools: tools, files: files);

    await editor.apply(
      library.items.single,
      MediaMetadataEdit(title: 'Novo', author: 'Outra'),
    );

    expect(library.items.single.title, 'Novo');
    expect(files.files.keys, [_path]);
  });

  test('regrava o arquivo e depois a biblioteca', () async {
    final updated = await apply();

    final spec = tools.tagRewrites.single;
    expect(spec.inputAudioPath, _path);
    expect(spec.outputAudioPath, _temp);
    expect((spec.title, spec.author), ('Novo', 'Coleção X'));
    expect(spec.audioFormat, item.audioFormat);
    expect(files.files, {_path: _rewritten});
    expect((updated.title, updated.author), ('Novo', 'Coleção X'));
    expect(updated.coverArtPath, item.coverArtPath);
    expect(updated.sourceUrl, item.sourceUrl);
    expect(updated.sourceProvider, item.sourceProvider);
    expect(updated.filePath, _path);
  });

  test('falha do ffmpeg mantém o original e apaga a cópia parcial', () async {
    tools.tagRewriteError = toolFailure('sem espaço');

    await expectLater(apply(), throwsA(isA<ArgyToolExecutionError>()));

    expectUntouched();
  });

  test('cópia vazia ou ausente não substitui o original', () async {
    for (final output in <List<int>?>[[], null]) {
      tools.onTagRewrite = (spec) {
        if (output != null) files.files[spec.outputAudioPath] = output;
      };

      await expectLater(apply(), throwsA(isA<ArgyToolExecutionError>()));

      expectUntouched();
    }
    expect(files.operations.where((o) => o.startsWith('replace')), isEmpty);
  });

  test('troca recusada mantém o original e a biblioteca', () async {
    files.replaceError = const ArgyPersistenceError('negado');

    await expectLater(apply(), throwsA(isA<ArgyPersistenceError>()));

    expectUntouched();
  });

  test('arquivo sumido é explicado sem chamar o ffmpeg', () async {
    files.files.clear();

    await expectLater(
      apply(),
      throwsA(
        isA<ArgyNotFoundError>().having(
          (error) => error.message,
          'message',
          contains(_path),
        ),
      ),
    );

    expect(tools.tagRewrites, isEmpty);
    expect(library.items.single.title, 'Antigo');
  });

  test('falha ao limpar não esconde o erro original', () async {
    tools.tagRewriteError = toolFailure('ffmpeg caiu');
    files.deleteError = const ArgyPersistenceError('não apagou');

    await expectLater(
      apply(),
      throwsA(
        isA<ArgyToolExecutionError>().having(
          (error) => error.message,
          'message',
          'ffmpeg caiu',
        ),
      ),
    );
  });

  test('banco indisponível: salvar de novo conclui a edição', () async {
    library.failsOnWrite = true;
    await expectLater(apply(), throwsA(isA<ArgyPersistenceError>()));
    expect(files.files, {_path: _rewritten});
    library.failsOnWrite = false;

    expect((await apply()).title, 'Novo');
  });

  test('a mesma faixa não é regravada duas vezes ao mesmo tempo', () async {
    final gate = tools.tagRewriteGate = Completer<void>();
    final first = apply();
    await pumpEventQueue();

    await expectLater(apply(), throwsA(isA<ArgyInvalidInputError>()));

    gate.complete();
    await first;
    expect(tools.tagRewrites, hasLength(1));
    await apply();
    expect(tools.tagRewrites, hasLength(2));
  });

  test('alterar so o padding nao chama o ffmpeg e salva no banco', () async {
    final updated = await editor.apply(
      item,
      MediaMetadataEdit(
        title: item.title,
        author: item.author,
        playbackStartSeconds: 10,
        playbackEndSeconds: 180,
      ),
    );

    expect(tools.tagRewrites, isEmpty);
    expect(files.files[_path], _original);
    expect(
      (updated.playbackStartSeconds, updated.playbackEndSeconds),
      (10, 180),
    );
    expect(
      (
        library.items.single.playbackStartSeconds,
        library.items.single.playbackEndSeconds,
      ),
      (10, 180),
    );
  });

  test('alterar tags junto com padding regrava arquivo e salva tudo', () async {
    final updated = await editor.apply(
      item,
      MediaMetadataEdit(
        title: 'Novo',
        author: 'Autor novo',
        playbackStartSeconds: 12,
        playbackEndSeconds: 190,
      ),
    );

    expect(tools.tagRewrites, hasLength(1));
    expect((updated.title, updated.author), ('Novo', 'Autor novo'));
    expect(
      (updated.playbackStartSeconds, updated.playbackEndSeconds),
      (12, 190),
    );
  });

  test('padding invalido rejeita antes de chamar ffmpeg ou salvar', () async {
    await expectLater(
      editor.apply(
        item,
        MediaMetadataEdit(
          title: 'Novo',
          author: 'Autor novo',
          playbackStartSeconds: 50,
          playbackEndSeconds: 30,
        ),
      ),
      throwsA(isA<ArgyInvalidInputError>()),
    );

    expect(tools.tagRewrites, isEmpty);
    expect(library.items.single.title, 'Antigo');
  });
}
