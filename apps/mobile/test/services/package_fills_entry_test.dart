import 'package:argy/domain/media/media_category.dart';
import 'package:argy/services/download_cancel_token.dart';
import 'package:argy/services/music_package_importer.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/entry_test_data.dart';
import '../support/package_rig.dart';
import '../support/package_test_data.dart';

void main() {
  const url = 'https://youtu.be/abc';

  Future<(PackageRig, PackagePreview)> open() async {
    final rig = PackageRig([
      packageTrack('a', sourceUrl: url, isCategoryManual: true),
      packageTrack('b', sourceUrl: 'https://youtu.be/nova'),
    ]);
    await rig.library.insertMediaItem(entryRecord('cel'));
    final preview = await rig.services.importer.inspect('/cache/pacote.zip');
    return (rig, preview);
  }

  test('importar preenche a entrada sem trocar a categoria', () async {
    final (rig, preview) = await open();
    expect(preview.tracks.first.alreadyInLibrary, isFalse);

    final result = await rig.services.importer.import(preview, {
      'a',
    }, cancelToken: DownloadCancelToken());

    expect(result.importedCount, 1);
    final item = rig.library.items.single;
    expect((item.id, item.title), ('cel', 'Meu nome'));
    expect(item.hasLocalAudio, isTrue);
    expect(item.category, MediaCategory.podcast);
  });

  test('cancelar esvazia a preenchida e apaga a criada', () async {
    final (rig, preview) = await open();
    final token = DownloadCancelToken();

    final result = await rig.services.importer.import(
      preview,
      {'a', 'b'},
      cancelToken: token,
      // Antes da segunda faixa: a primeira já preencheu a entrada.
      onProgress: (done, total) {
        if (done == 1) token.cancel();
      },
    );

    expect(result.wasCancelled, isTrue);
    final after = rig.library.items.single;
    expect(after.id, 'cel');
    expect(after.hasLocalAudio, isFalse);
    expect(rig.files.files, isEmpty);
  });
}
