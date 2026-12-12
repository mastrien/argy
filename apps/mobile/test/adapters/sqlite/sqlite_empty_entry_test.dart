import 'package:argy/adapters/sqlite/sqlite_media_library.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../support/entry_test_data.dart';
import '../../support/open_test_database.dart';

void main() {
  late Database database;
  late SqliteMediaLibrary library;

  setUp(() async {
    database = await openInMemoryArgyDatabase();
    library = SqliteMediaLibrary(database);
  });
  tearDown(() => database.close());

  Future<MediaItem> only() async =>
      (await library.listMediaItems(const MediaLibraryFilter())).single;

  test('preencher mantém o que é do usuário; esvaziar desfaz', () async {
    await library.insertMediaItem(entryRecord('cel', audioHash: 'h'));
    expect(await library.findByAudioHash('h'), isNull);
    final audio = entryRecord(
      'novo',
      filePath: '/novo.mp3',
      audioHash: 'n',
      category: null,
    );

    expect(await library.fillEmptyEntry('cel', audio), isTrue);
    expect(await library.fillEmptyEntry('cel', audio), isFalse);

    final filled = await only();
    expect(
      (filled.id, filled.title, filled.filePath),
      ('cel', 'Meu nome', '/novo.mp3'),
    );
    expect(filled.category, MediaCategory.podcast);
    expect((await library.findByAudioHash('n'))?.id, 'cel');

    await library.emptyEntry('cel');
    expect((await only()).hasLocalAudio, isFalse);
  });

  test('uma categoria escolhida agora vale', () async {
    await library.insertMediaItem(entryRecord('cel'));

    await library.fillEmptyEntry(
      'cel',
      entryRecord('n', filePath: '/n.mp3', category: MediaCategory.music),
    );

    expect((await only()).category, MediaCategory.music);
    expect((await only()).isCategoryManual, isTrue);
  });
}
