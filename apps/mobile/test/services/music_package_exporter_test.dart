import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/media/audio_output_format.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:argy/services/download_cancel_token.dart';
import 'package:argy/services/music_package_exporter.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_audio_file_store.dart';
import '../support/fake_music_package_ports.dart';
import '../support/in_memory_library_ports.dart';

MediaItem _item(
  String id, {
  String? cover,
  AudioOutputFormat format = AudioOutputFormat.mp3,
}) => MediaItem(
  id: id,
  title: 'Título $id',
  author: 'Autor $id',
  sourceUrl: 'https://example.com/$id',
  sourceProvider: sampleMediaItem(id).sourceProvider,
  durationSeconds: 300,
  category: sampleMediaItem(id).category,
  isCategoryManual: true,
  audioFormat: format,
  bitrateKbps: 192,
  filePath: '/music/$id.${format.name}',
  coverArtPath: cover,
  lastPositionSeconds: 0,
  createdAtEpochMs: 5,
);

void main() {
  late FakeAudioFileStore store;
  late FakeMusicPackageWriter writer;
  late MusicPackageExporter exporter;
  final now = DateTime(2026, 12, 1, 9, 5, 7);

  setUp(() {
    store = FakeAudioFileStore();
    writer = FakeMusicPackageWriter()..store = store;
    exporter = MusicPackageExporter(
      writer: writer,
      files: store,
      appVersion: '0.2.0',
      clock: () => now,
    );
  });

  Future<PackageExportResult> export(
    List<MediaItem> items, {
    DownloadCancelToken? token,
  }) => exporter.export(
    items,
    directory: '/music/Pacotes',
    cancelToken: token ?? DownloadCancelToken(),
  );

  test('grava o manifesto e os arquivos, na ordem escolhida', () async {
    store.files['/music/a.mp3'] = [1];
    store.files['/music/b.flac'] = [2];
    store.files['/covers/b.png'] = [3];

    final result = await export([
      _item('a'),
      _item('b', cover: '/covers/b.png', format: AudioOutputFormat.flac),
    ]);

    final (zip, manifest, files) = writer.writes.single;
    expect(zip, '/music/Pacotes/argy-pacote-20261201-090507.zip.part');
    expect(manifest.appVersion, '0.2.0');
    expect(manifest.createdAtEpochMs, now.millisecondsSinceEpoch);
    expect(manifest.tracks.map((t) => (t.id, t.audioEntry, t.coverEntry)), [
      ('a', 'audio/1.mp3', null),
      ('b', 'audio/2.flac', 'covers/2.png'),
    ]);
    expect(manifest.tracks[0].title, 'Título a');
    expect(manifest.tracks[0].isCategoryManual, isTrue);
    expect(manifest.tracks[0].createdAtEpochMs, 5);
    expect(files.map((f) => (f.entry, f.localPath)), [
      ('audio/1.mp3', '/music/a.mp3'),
      ('audio/2.flac', '/music/b.flac'),
      ('covers/2.png', '/covers/b.png'),
    ]);
    expect(result.path, '/music/Pacotes/argy-pacote-20261201-090507.zip');
    expect(result.exportedCount, 2);
    expect(result.skipped, isEmpty);
  });

  test('o mesmo item repetido entra uma vez só', () async {
    store.files['/music/a.mp3'] = [1];

    final result = await export([_item('a'), _item('a')]);

    expect(result.exportedCount, 1);
    expect(writer.writes.single.$2.tracks, hasLength(1));
    expect(writer.writes.single.$3, hasLength(1));
  });

  test('só tira o .part depois de gravar tudo', () async {
    store.files['/music/a.mp3'] = [1];

    final result = await export([_item('a')]);

    expect(store.files.containsKey(result.path), isTrue);
    expect(store.files.keys.any((p) => p.endsWith('.part')), isFalse);
    expect(store.operations.single, startsWith('replace '));
  });

  test('pula faixa sem arquivo de áudio e informa', () async {
    store.files['/music/b.mp3'] = [2];
    store.files['/music/c.mp3'] = <int>[];

    final result = await export([_item('a'), _item('b'), _item('c')]);

    expect(result.exportedCount, 1);
    expect(result.skipped.map((s) => s.title), ['Título a', 'Título c']);
    expect(writer.writes.single.$2.tracks.single.id, 'b');
  });

  test('capa ausente, remota ou de tipo estranho fica de fora', () async {
    for (final id in ['a', 'b', 'c', 'd']) {
      store.files['/music/$id.mp3'] = [1];
    }
    store.files['https://img.example.com/b.jpg'] = [1];
    store.files['/covers/c.exe'] = [1];
    store.files['/covers/d'] = [1];

    await export([
      _item('a', cover: '/covers/falta.jpg'),
      _item('b', cover: 'https://img.example.com/b.jpg'),
      _item('c', cover: '/covers/c.exe'),
      _item('d', cover: '/covers/d'),
    ]);

    final (_, manifest, files) = writer.writes.single;
    expect(manifest.tracks.map((t) => t.coverEntry), everyElement(isNull));
    expect(files.every((f) => f.entry.startsWith('audio/')), isTrue);
  });

  test('extensão de capa em maiúsculas é normalizada', () async {
    store.files['/music/a.mp3'] = [1];
    store.files['/covers/a.JPG'] = [1];

    await export([_item('a', cover: '/covers/a.JPG')]);

    expect(writer.writes.single.$2.tracks.single.coverEntry, 'covers/1.jpg');
  });

  test('sem faixas, ou sem nenhum arquivo, recusa sem gravar', () async {
    await expectLater(export([]), throwsA(isA<ArgyInvalidInputError>()));
    await expectLater(export([_item('a')]), throwsA(isA<ArgyNotFoundError>()));

    expect(writer.writes, isEmpty);
  });

  test('falha ou cancelamento na gravação apaga o .part', () async {
    store.files['/music/a.mp3'] = [1];
    writer.error = const ArgyPersistenceError('disco cheio');

    await expectLater(
      export([_item('a')]),
      throwsA(isA<ArgyPersistenceError>()),
    );

    expect(store.files.keys.any((p) => p.contains('Pacotes')), isFalse);
    expect(store.operations, contains(startsWith('delete /music/Pacotes/')));

    writer.error = const DownloadCancelled('cancelado');
    await expectLater(export([_item('a')]), throwsA(isA<DownloadCancelled>()));
    expect(store.files.keys.any((p) => p.contains('Pacotes')), isFalse);
  });

  test('não sobrescreve um pacote do mesmo segundo', () async {
    store.files['/music/a.mp3'] = [1];
    store.files['/music/Pacotes/argy-pacote-20261201-090507.zip'] = [7];
    store.files['/music/Pacotes/argy-pacote-20261201-090507-2.zip'] = [7];

    final result = await export([_item('a')]);

    expect(result.path, '/music/Pacotes/argy-pacote-20261201-090507-3.zip');
    expect(store.files['/music/Pacotes/argy-pacote-20261201-090507.zip'], [7]);
  });

  test('pasta com barra final não duplica a barra', () async {
    store.files['/music/a.mp3'] = [1];

    final result = await exporter.export(
      [_item('a')],
      directory: '/music/Pacotes/',
      cancelToken: DownloadCancelToken(),
    );

    expect(result.path, startsWith('/music/Pacotes/argy-pacote-'));
  });
}
