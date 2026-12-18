import 'dart:io';

import 'package:argy/adapters/media/local_audio_file_store.dart';
import 'package:argy/domain/package/music_package_manifest.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'remove apenas arquivos com o prefixo e preserva áudio e subpastas',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'argy_import_leftovers_',
      );
      addTearDown(() => directory.delete(recursive: true));

      final leftoverA = File('${directory.path}/${importTempFilePrefix}a.mp3')
        ..writeAsBytesSync([1, 2]);
      final leftoverB = File('${directory.path}/${importTempFilePrefix}b.flac')
        ..writeAsBytesSync([3, 4]);
      final audio = File('${directory.path}/Faixa_m1.mp3')
        ..writeAsBytesSync([5, 6]);
      final otherHidden = File('${directory.path}/.outro-oculto')
        ..writeAsBytesSync([7]);
      final subfolder = Directory(
        '${directory.path}/${importTempFilePrefix}subpasta',
      )..createSync();

      const store = LocalAudioFileStore();
      await store.deleteFilesWithPrefix(directory.path, importTempFilePrefix);

      expect(await leftoverA.exists(), isFalse);
      expect(await leftoverB.exists(), isFalse);
      expect(await audio.exists(), isTrue);
      expect(await otherHidden.exists(), isTrue);
      expect(await subfolder.exists(), isTrue);

      await store.deleteFilesWithPrefix(
        '${directory.path}/pasta-inexistente',
        importTempFilePrefix,
      );
    },
  );
}
