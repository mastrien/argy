import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:argy/adapters/package/zip_music_package_reader.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/package/music_package_manifest.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/package_test_data.dart';
import '../../support/zip_package_fixtures.dart';

const ZipMusicPackageReader _reader = ZipMusicPackageReader();

void main() {
  useTempPackageDirectory();

  group('pacotes recusados', () {
    List<int> track({
      String audio = 'audio/a.mp3',
      Map<String, Object?> override = const {},
    }) {
      final json = validManifestJson();
      firstTrackOf(json)
        ..['audioEntry'] = audio
        ..addAll(override);
      return manifestBytes(json);
    }

    test('arquivo que não é zip', () async {
      final text = packageTestPath('texto.zip');
      File(text).writeAsStringSync('isto não é um zip');

      await expectInvalid(_reader.open(text), contains('.zip'));
    });

    test('zip cortado no meio', () async {
      final good = zipOf({
        'manifest.json': track(),
        'audio/a.mp3': sampleBytes(5000, 1),
      }, name: 'bom.zip');
      final bytes = File(good).readAsBytesSync();
      final cut = packageTestPath('cortado.zip');
      File(cut).writeAsBytesSync(bytes.sublist(0, bytes.length ~/ 2));

      await expectInvalid(_reader.open(cut));
    });

    test('sem manifesto', () async {
      final zip = zipOf({'audio/a.mp3': sampleBytes(100, 1)});

      await expectInvalid(_reader.open(zip), contains('manifest.json'));
    });

    test('manifesto que não é JSON, ou JSON de outro tipo', () async {
      for (final content in [
        utf8.encode('{ quebrado'),
        utf8.encode('[1,2]'),
        [0xFF, 0xFE, 0xFD],
      ]) {
        final zip = zipOf({'manifest.json': content});

        await expectInvalid(_reader.open(zip));
      }
    });

    test('manifesto grande demais', () async {
      final zip = zipOf({
        'manifest.json': List.filled(maxPackageManifestBytes + 1, 0x20),
      });

      await expectInvalid(_reader.open(zip), contains('grande demais'));
    });

    test('arquivo listado que falta ou está vazio', () async {
      final missing = zipOf({'manifest.json': track()}, name: 'falta.zip');
      final empty = zipOf({
        'manifest.json': track(),
        'audio/a.mp3': <int>[],
      }, name: 'vazio.zip');

      await expectInvalid(_reader.open(missing), contains('audio/a.mp3'));
      await expectInvalid(_reader.open(empty), contains('audio/a.mp3'));
    });

    test('nome de arquivo com caminho perigoso no manifesto', () async {
      for (final name in [
        '../fora.mp3',
        'audio/../../fora.mp3',
        '/etc/passwd.mp3',
        'audio\\a.mp3',
      ]) {
        final zip = zipOf({
          'manifest.json': track(audio: name),
          name: sampleBytes(100, 1),
        });

        await expectInvalid(_reader.open(zip), contains('inválido'));
      }
    });

    test('o que está no zip e fora do manifesto é ignorado', () async {
      final zip = zipOf({
        'manifest.json': track(),
        'audio/a.mp3': sampleBytes(100, 1),
        '../../fora.txt': sampleBytes(10, 1),
        'extra/lixo.bin': sampleBytes(10, 1),
      });

      final package = await _reader.open(zip);

      expect(package.manifest.tracks, hasLength(1));
      expect(() => package.sizeOf('extra/lixo.bin'), returnsNormally);
      expect(package.sizeOf('extra/lixo.bin'), 0);
    });

    test('arquivos comprimidos são recusados (zip bomba)', () async {
      final archive = Archive()
        ..addFile(ArchiveFile.bytes('manifest.json', track()))
        ..addFile(ArchiveFile.bytes('audio/a.mp3', List.filled(300000, 0)));
      final zip = packageTestPath('bomba.zip');
      File(zip).writeAsBytesSync(ZipEncoder().encodeBytes(archive));

      await expectInvalid(_reader.open(zip), contains('comprimidos'));
    });

    test('limites de tamanho por arquivo e do pacote', () async {
      final zip = zipOf({
        'manifest.json': track(),
        'audio/a.mp3': sampleBytes(1000, 1),
      });

      await expectInvalid(
        const ZipMusicPackageReader(maxEntryBytes: 999).open(zip),
        contains('grande demais'),
      );
      await expectInvalid(
        const ZipMusicPackageReader(maxTotalBytes: 999).open(zip),
        contains('grande demais'),
      );
      final ok = await const ZipMusicPackageReader(
        maxEntryBytes: 1000,
        maxTotalBytes: 1000,
      ).open(zip);
      expect(ok.sizeOf('audio/a.mp3'), 1000);
    });

    test('conteúdo adulterado é detectado na extração', () async {
      final audio = sampleBytes(20000, 5);
      final zip = zipOf({'manifest.json': track(), 'audio/a.mp3': audio});
      final bytes = File(zip).readAsBytesSync();
      // O áudio está guardado sem compressão: acha o trecho e troca um byte.
      final at = indexOfBytes(bytes, audio.sublist(100, 140));
      expect(at, isNonNegative);
      bytes[at + 5] ^= 0xFF;
      File(zip).writeAsBytesSync(bytes);

      Object? failure;
      try {
        final package = await _reader.open(zip);
        await package.extractTo(
          'audio/a.mp3',
          packageTestPath('adulterado.mp3'),
        );
      } on ArgyError catch (error) {
        failure = error;
      }

      expect(failure, isA<ArgyInvalidInputError>());
      expect(File(packageTestPath('adulterado.mp3')).existsSync(), isFalse);
    });

    test('zip com a mesma entrada duas vezes', () async {
      final path = packageTestPath('duplicado.zip');
      // O `Archive` já descarta nomes repetidos; o codificador em disco não.
      final encoder = ZipFileEncoder()
        ..create(path, level: ZipFileEncoder.store)
        ..addArchiveFile(ArchiveFile.bytes('manifest.json', track()))
        ..addArchiveFile(ArchiveFile.bytes('audio/a.mp3', sampleBytes(100, 1)))
        ..addArchiveFile(ArchiveFile.bytes('audio/a.mp3', sampleBytes(100, 2)))
        ..closeSync();
      expect(File(path).existsSync(), isTrue);
      expect(encoder, isNotNull);

      await expectInvalid(_reader.open(path), contains('repete'));
    });

    test('diretório com o nome de uma entrada listada não conta', () async {
      final path = packageTestPath('pasta.zip');
      final archive = Archive()
        ..addFile(ArchiveFile.bytes('manifest.json', track()))
        ..addFile(ArchiveFile.directory('audio/a.mp3'));
      File(path).writeAsBytesSync(ZipEncoder().encodeBytes(archive, level: 0));

      await expectInvalid(_reader.open(path), contains('audio/a.mp3'));
    });
  });
}
