import 'package:argy/adapters/sqlite/sqlite_media_library.dart';
import 'package:argy/adapters/sqlite/sqlite_playlist_library.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/media/audio_output_format.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../support/open_test_database.dart';

NewMediaItemRecord _record(
  String id, {
  String title = 'Faixa',
  String author = 'Autor',
  int durationSeconds = 180,
  MediaCategory? manualCategory,
  int bitrateKbps = 320,
  int createdAtEpochMs = 1,
  String? coverArtPath,
}) => NewMediaItemRecord(
  id: id,
  title: title,
  author: author,
  sourceUrl: 'https://youtu.be/$id',
  sourceProvider: MediaSourceProvider.youtube,
  durationSeconds: durationSeconds,
  audioFormat: AudioOutputFormat.mp3,
  bitrateKbps: bitrateKbps,
  filePath: '/music/$id.mp3',
  manualCategory: manualCategory,
  coverArtPath: coverArtPath,
  createdAtEpochMs: createdAtEpochMs,
);

void main() {
  late Database database;
  late SqliteMediaLibrary media;
  late SqlitePlaylistLibrary playlists;

  setUp(() async {
    database = await openInMemoryArgyDatabase();
    media = SqliteMediaLibrary(database);
    playlists = SqlitePlaylistLibrary(database);
  });

  tearDown(() => database.close());

  test('1200 s é música e 1201 s é podcast', () async {
    final atLimit = await media.insertMediaItem(
      _record('a', durationSeconds: 1200),
    );
    final overLimit = await media.insertMediaItem(
      _record('b', durationSeconds: 1201),
    );

    expect(atLimit.category, MediaCategory.music);
    expect(atLimit.isCategoryManual, isFalse);
    expect(overLimit.category, MediaCategory.podcast);
    expect(overLimit.isCategoryManual, isFalse);
  });

  test('todos os campos gravados voltam na leitura', () async {
    await media.insertMediaItem(
      _record(
        'a',
        title: ' Título ',
        author: ' Autor ',
        coverArtPath: '/capas/a.jpg',
      ),
    );

    final item = (await media.listMediaItems(
      const MediaLibraryFilter(),
    )).single;

    expect(item.title, 'Título');
    expect(item.author, 'Autor');
    expect(item.coverArtPath, '/capas/a.jpg');
    expect(item.sourceProvider, MediaSourceProvider.youtube);
    expect(item.audioFormat, AudioOutputFormat.mp3);
    expect(item.bitrateKbps, 320);
    expect(item.filePath, '/music/a.mp3');
    expect(item.lastPositionSeconds, 0);
  });

  test('categoria manual na inserção vence a duração', () async {
    final item = await media.insertMediaItem(
      _record('a', durationSeconds: 5000, manualCategory: MediaCategory.music),
    );

    expect(item.category, MediaCategory.music);
    expect(item.isCategoryManual, isTrue);
  });

  test(
    'reclassificar grava a escolha manual e ela é relida do banco',
    () async {
      await media.insertMediaItem(_record('a', durationSeconds: 60));

      final updated = await media.updateMediaCategory(
        'a',
        MediaCategory.podcast,
      );
      final reloaded = (await media.listMediaItems(
        const MediaLibraryFilter(),
      )).single;

      expect(updated.isCategoryManual, isTrue);
      expect(reloaded.category, MediaCategory.podcast);
      expect(reloaded.isCategoryManual, isTrue);
    },
  );

  test(
    'filtra por categoria e busca em título e autor, mais novos antes',
    () async {
      await media.insertMediaItem(
        _record('a', title: 'Rock Forte', author: 'Banda', createdAtEpochMs: 1),
      );
      await media.insertMediaItem(
        _record('b', title: 'Calma', author: 'Rocky', createdAtEpochMs: 2),
      );
      await media.insertMediaItem(
        _record('c', title: 'Conversa', durationSeconds: 3000),
      );

      final music = await media.listMediaItems(
        const MediaLibraryFilter(category: MediaCategory.music),
      );
      final search = await media.listMediaItems(
        const MediaLibraryFilter(searchQuery: '  ROCK '),
      );

      expect(music.map((item) => item.id), ['b', 'a']);
      expect(search.map((item) => item.id), ['b', 'a']);
    },
  );

  test('% e _ digitados na busca não viram curingas', () async {
    await media.insertMediaItem(_record('a', title: '100% puro'));
    await media.insertMediaItem(_record('b', title: 'Outra coisa'));

    final percent = await media.listMediaItems(
      const MediaLibraryFilter(searchQuery: '%'),
    );
    final underscore = await media.listMediaItems(
      const MediaLibraryFilter(searchQuery: '_'),
    );

    expect(percent.map((item) => item.id), ['a']);
    expect(underscore, isEmpty);
  });

  test('rejeita título vazio e bitrate fora da lista', () async {
    await expectLater(
      () => media.insertMediaItem(_record('a', title: '   ')),
      throwsA(isA<ArgyInvalidInputError>()),
    );
    await expectLater(
      () => media.insertMediaItem(_record('a', bitrateKbps: 100)),
      throwsA(isA<ArgyInvalidInputError>()),
    );
    expect(await media.listMediaItems(const MediaLibraryFilter()), isEmpty);
  });

  test('id duplicado vira ArgyPersistenceError', () async {
    await media.insertMediaItem(_record('a'));

    await expectLater(
      () => media.insertMediaItem(_record('a')),
      throwsA(isA<ArgyPersistenceError>()),
    );
  });

  test('operar em mídia inexistente lança ArgyNotFoundError', () async {
    await expectLater(
      () => media.updateMediaCategory('x', MediaCategory.music),
      throwsA(isA<ArgyNotFoundError>()),
    );
    await expectLater(
      () => media.deleteMediaItem('x'),
      throwsA(isA<ArgyNotFoundError>()),
    );
  });

  test('apagar a mídia remove suas entradas de playlist em cascata', () async {
    await media.insertMediaItem(_record('a'));
    await media.insertMediaItem(_record('b'));
    await playlists.createPlaylist('p', 'Favoritas', 1);
    await playlists.addTrackToPlaylist('p', 'a');
    await playlists.addTrackToPlaylist('p', 'b');

    await media.deleteMediaItem('a');

    final tracks = await playlists.listPlaylistTracks('p');
    final rows = await database.query('playlist_tracks');
    expect(tracks.map((item) => item.id), ['b']);
    expect(rows, hasLength(1));
    expect((await playlists.listPlaylists()).single.trackCount, 1);
  });

  test('adição em lote segue a ordem pedida e ignora repetidas', () async {
    for (final id in ['a', 'b', 'c', 'd']) {
      await media.insertMediaItem(_record(id));
    }
    await playlists.createPlaylist('p', 'Lote', 1);
    await playlists.addTrackToPlaylist('p', 'b');

    await playlists.addTracksToPlaylist('p', ['d', 'b', 'a', 'd', 'c']);
    await playlists.addTracksToPlaylist('p', []);

    final tracks = await playlists.listPlaylistTracks('p');
    expect(tracks.map((track) => track.id), ['b', 'd', 'a', 'c']);
    final rows = await database.query(
      'playlist_tracks',
      columns: ['position'],
      orderBy: 'position',
    );
    // Repetidas não consomem posição.
    expect(rows.map((row) => row['position']), [0, 1, 2, 3]);
  });

  test('lote com faixa inexistente não adiciona nenhuma', () async {
    await media.insertMediaItem(_record('a'));
    await playlists.createPlaylist('p', 'Lote', 1);

    await expectLater(
      playlists.addTracksToPlaylist('p', ['a', 'sumiu']),
      throwsA(isA<ArgyNotFoundError>()),
    );
    await expectLater(
      playlists.addTracksToPlaylist('nao-existe', ['a']),
      throwsA(isA<ArgyNotFoundError>()),
    );

    expect(await playlists.listPlaylistTracks('p'), isEmpty);
  });

  test('editar título e autor preserva todo o resto', () async {
    await media.insertMediaItem(
      _record('a', durationSeconds: 3000, coverArtPath: '/capas/a.jpg'),
    );
    final before = await media.updatePlaybackPosition('a', 120);

    final after = await media.updateMediaMetadata(
      'a',
      title: 'Novo "título"',
      author: '',
    );

    expect((after.title, after.author), ('Novo "título"', ''));
    expect(after.coverArtPath, '/capas/a.jpg');
    expect(after.sourceUrl, before.sourceUrl);
    expect(after.sourceProvider, before.sourceProvider);
    expect(after.filePath, before.filePath);
    expect(after.category, before.category);
    expect(after.isCategoryManual, isFalse);
    expect(after.lastPositionSeconds, 120);
    expect(after.createdAtEpochMs, before.createdAtEpochMs);
    await expectLater(
      media.updateMediaMetadata('sumiu', title: 'x', author: 'y'),
      throwsA(isA<ArgyNotFoundError>()),
    );
  });

  test('apagar a playlist remove as entradas e preserva as mídias', () async {
    await media.insertMediaItem(_record('a'));
    await playlists.createPlaylist('p', 'Favoritas', 1);
    await playlists.addTrackToPlaylist('p', 'a');

    await playlists.deletePlaylist('p');

    expect(await database.query('playlist_tracks'), isEmpty);
    expect(
      await media.listMediaItems(const MediaLibraryFilter()),
      hasLength(1),
    );
  });

  test('faixas mantêm a ordem de inserção e não duplicam', () async {
    for (final id in ['a', 'b', 'c']) {
      await media.insertMediaItem(_record(id));
    }
    await playlists.createPlaylist('p', 'Ordem', 1);
    for (final id in ['c', 'a', 'b', 'a']) {
      await playlists.addTrackToPlaylist('p', id);
    }
    await playlists.removeTrackFromPlaylist('p', 'a');
    await playlists.addTrackToPlaylist('p', 'a');

    final tracks = await playlists.listPlaylistTracks('p');

    expect(tracks.map((item) => item.id), ['c', 'b', 'a']);
  });

  test(
    'playlist exige nome e faixa exige playlist e mídia existentes',
    () async {
      await media.insertMediaItem(_record('a'));
      await playlists.createPlaylist('p', '  Nome  ', 1);

      await expectLater(
        () => playlists.createPlaylist('q', '  ', 1),
        throwsA(isA<ArgyInvalidInputError>()),
      );
      await expectLater(
        () => playlists.addTrackToPlaylist('nao-existe', 'a'),
        throwsA(isA<ArgyNotFoundError>()),
      );
      await expectLater(
        () => playlists.addTrackToPlaylist('p', 'nao-existe'),
        throwsA(isA<ArgyNotFoundError>()),
      );
      expect((await playlists.listPlaylists()).single.name, 'Nome');
    },
  );

  test('posição de reprodução é gravada com clamp e relida do banco', () async {
    await media.insertMediaItem(_record('p', durationSeconds: 1900));

    final saved = await media.updatePlaybackPosition('p', 745);
    expect(saved.lastPositionSeconds, 745);
    expect(
      (await media.updatePlaybackPosition('p', 2400)).lastPositionSeconds,
      1900,
    );
    expect(
      (await media.updatePlaybackPosition('p', -5)).lastPositionSeconds,
      0,
    );

    await media.updatePlaybackPosition('p', 300);
    final reloaded = (await media.listMediaItems(
      const MediaLibraryFilter(),
    )).single;
    expect(reloaded.lastPositionSeconds, 300);
    await expectLater(
      () => media.updatePlaybackPosition('nada', 1),
      throwsA(isA<ArgyNotFoundError>()),
    );
  });
}
