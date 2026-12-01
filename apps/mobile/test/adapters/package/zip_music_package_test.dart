import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:argy/adapters/package/zip_music_package_reader.dart';
import 'package:argy/adapters/package/zip_music_package_writer.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/package/music_package_manifest.dart';
import 'package:argy/services/download_cancel_token.dart';
import 'package:argy/services/music_package_ports.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/package_test_data.dart';

const ZipMusicPackageWriter _writer = ZipMusicPackageWriter();
const ZipMusicPackageReader _reader = ZipMusicPackageReader();

late Directory _dir;

String _path(String name) => '${_dir.path}/$name';

List<int> _bytes(int length, int seed) => [
  for (var i = 0; i < length; i++) (i * 7 + seed) % 251,
];

Future<String> _source(String name, List<int> bytes) async {
  final file = File(_path(name));
  await file.writeAsBytes(bytes);
  return file.path;
}

/// Zip montado à mão, para os casos que o app nunca grava.
String _zipOf(Map<String, List<int>> entries, {String name = 'feito.zip'}) {
  final path = _path(name);
  final encoder = ZipFileEncoder()..create(path, level: ZipFileEncoder.store);
  entries.forEach((entry, bytes) {
    encoder.addArchiveFile(ArchiveFile.bytes(entry, bytes));
  });
  encoder.closeSync();
  return path;
}

List<int> _manifestBytes(Map<String, Object?> json) =>
    utf8.encode(jsonEncode(json));

Future<void> expectInvalid(Future<Object?> action, [Object? message]) =>
    expectLater(
      action,
      throwsA(
        isA<ArgyInvalidInputError>().having(
          (error) => error.message,
          'message',
          message ?? isNotEmpty,
        ),
      ),
    );

void main() {
  setUp(() => _dir = Directory.systemTemp.createTempSync('argy-zip-'));
  tearDown(() async {
    // No Windows, o isolate encerrado solta os arquivos com algum atraso.
    for (var attempt = 0; ; attempt++) {
      try {
        _dir.deleteSync(recursive: true);
        return;
      } on FileSystemException {
        if (attempt == 10) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
    }
  });

  group('gravar e ler um pacote', () {
    late String zip;
    late List<int> audioA;
    late List<int> coverA;
    late List<int> audioB;

    Future<void> writeSample({PackageProgress? onProgress}) async {
      audioA = _bytes(200000, 1);
      coverA = _bytes(3000, 2);
      audioB = _bytes(50000, 3);
      zip = _path('pacote.zip');
      await _writer.write(
        zip,
        packageManifest([packageTrack('a', hasCover: true), packageTrack('b')]),
        [
          PackageSourceFile(
            entry: 'audio/a.mp3',
            localPath: await _source('a.mp3', audioA),
          ),
          PackageSourceFile(
            entry: 'covers/a.jpg',
            localPath: await _source('a.jpg', coverA),
          ),
          PackageSourceFile(
            entry: 'audio/b.mp3',
            localPath: await _source('b.mp3', audioB),
          ),
        ],
        cancelToken: DownloadCancelToken(),
        onProgress: onProgress,
      );
    }

    test('o conteúdo volta idêntico, byte a byte', () async {
      await writeSample();

      final package = await _reader.open(zip);

      expect(package.manifest.tracks.map((t) => t.id), ['a', 'b']);
      expect(package.sizeOf('audio/a.mp3'), 200000);
      expect(package.sizeOf('covers/a.jpg'), 3000);
      await package.extractTo('audio/a.mp3', _path('saida-a.mp3'));
      await package.extractTo('covers/a.jpg', _path('saida-a.jpg'));
      await package.extractTo('audio/b.mp3', _path('saida-b.mp3'));
      expect(File(_path('saida-a.mp3')).readAsBytesSync(), audioA);
      expect(File(_path('saida-a.jpg')).readAsBytesSync(), coverA);
      expect(File(_path('saida-b.mp3')).readAsBytesSync(), audioB);
      await package.close();
    });

    test(
      'o áudio é guardado sem compressão e o progresso é informado',
      () async {
        final seen = <(int, int)>[];
        await writeSample(onProgress: (done, total) => seen.add((done, total)));

        expect(seen, [(1, 3), (2, 3), (3, 3)]);
        final size = File(zip).lengthSync();
        expect(size, greaterThan(250000));
        expect(size, lessThan(260000));
      },
    );

    test('um arquivo de origem que some falha sem deixar o zip', () async {
      final target = _path('quebrado.zip');

      await expectLater(
        _writer.write(
          target,
          packageManifest([packageTrack('a')]),
          [
            PackageSourceFile(
              entry: 'audio/a.mp3',
              localPath: _path('nao-existe.mp3'),
            ),
          ],
          cancelToken: DownloadCancelToken(),
        ),
        throwsA(isA<ArgyError>()),
      );

      expect(File(target).existsSync(), isFalse);
    });

    test('já cancelado, não grava nada', () async {
      final token = DownloadCancelToken()..cancel();

      await expectLater(
        _writer.write(
          _path('cancelado.zip'),
          packageManifest([packageTrack('a')]),
          [
            PackageSourceFile(
              entry: 'audio/a.mp3',
              localPath: await _source('a.mp3', [1]),
            ),
          ],
          cancelToken: token,
        ),
        throwsA(isA<DownloadCancelled>()),
      );

      expect(File(_path('cancelado.zip')).existsSync(), isFalse);
    });

    test('cancelar no meio interrompe e apaga o parcial', () async {
      final token = DownloadCancelToken();
      final reported = <int>[];
      final files = [
        for (var i = 0; i < 40; i++)
          PackageSourceFile(
            entry: 'audio/f$i.mp3',
            localPath: await _source('f$i.mp3', _bytes(2000000, i)),
          ),
      ];
      final manifest = packageManifest([
        for (var i = 0; i < 40; i++) packageTrack('f$i'),
      ]);

      await expectLater(
        _writer.write(
          _path('grande.zip'),
          manifest,
          files,
          cancelToken: token,
          onProgress: (done, total) {
            reported.add(done);
            if (done == 2) token.cancel();
          },
        ),
        throwsA(isA<DownloadCancelled>()),
      );

      // Para de copiar logo após o aviso, em vez de gravar as 40 faixas.
      expect(reported.last, lessThan(40));

      expect(File(_path('grande.zip')).existsSync(), isFalse);
    });

    test('extração cancelada apaga o arquivo parcial', () async {
      await writeSample();
      final package = await _reader.open(zip);
      final token = DownloadCancelToken()..cancel();

      await expectLater(
        package.extractTo('audio/a.mp3', _path('x.mp3'), cancelToken: token),
        throwsA(isA<DownloadCancelled>()),
      );

      expect(File(_path('x.mp3')).existsSync(), isFalse);
    });

    test('pedir uma entrada que não está no manifesto é recusado', () async {
      await writeSample();
      final package = await _reader.open(zip);

      await expectInvalid(
        package.extractTo('manifest.json', _path('m.json')),
        contains('não tem'),
      );
      await expectInvalid(
        package.extractTo('../fora.mp3', _path('f.mp3')),
        contains('não tem'),
      );
    });
  });

  group('pacotes recusados', () {
    List<int> track({
      String audio = 'audio/a.mp3',
      Map<String, Object?> override = const {},
    }) {
      final json = validManifestJson();
      firstTrackOf(json)
        ..['audioEntry'] = audio
        ..addAll(override);
      return _manifestBytes(json);
    }

    test('arquivo que não é zip', () async {
      final text = _path('texto.zip');
      File(text).writeAsStringSync('isto não é um zip');

      await expectInvalid(_reader.open(text), contains('.zip'));
    });

    test('zip cortado no meio', () async {
      final good = _zipOf({
        'manifest.json': track(),
        'audio/a.mp3': _bytes(5000, 1),
      }, name: 'bom.zip');
      final bytes = File(good).readAsBytesSync();
      final cut = _path('cortado.zip');
      File(cut).writeAsBytesSync(bytes.sublist(0, bytes.length ~/ 2));

      await expectInvalid(_reader.open(cut));
    });

    test('sem manifesto', () async {
      final zip = _zipOf({'audio/a.mp3': _bytes(100, 1)});

      await expectInvalid(_reader.open(zip), contains('manifest.json'));
    });

    test('manifesto que não é JSON, ou JSON de outro tipo', () async {
      for (final content in [
        utf8.encode('{ quebrado'),
        utf8.encode('[1,2]'),
        [0xFF, 0xFE, 0xFD],
      ]) {
        final zip = _zipOf({'manifest.json': content});

        await expectInvalid(_reader.open(zip));
      }
    });

    test('manifesto grande demais', () async {
      final zip = _zipOf({
        'manifest.json': List.filled(maxPackageManifestBytes + 1, 0x20),
      });

      await expectInvalid(_reader.open(zip), contains('grande demais'));
    });

    test('arquivo listado que falta ou está vazio', () async {
      final missing = _zipOf({'manifest.json': track()}, name: 'falta.zip');
      final empty = _zipOf({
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
        final zip = _zipOf({
          'manifest.json': track(audio: name),
          name: _bytes(100, 1),
        });

        await expectInvalid(_reader.open(zip), contains('inválido'));
      }
    });

    test('o que está no zip e fora do manifesto é ignorado', () async {
      final zip = _zipOf({
        'manifest.json': track(),
        'audio/a.mp3': _bytes(100, 1),
        '../../fora.txt': _bytes(10, 1),
        'extra/lixo.bin': _bytes(10, 1),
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
      final zip = _path('bomba.zip');
      File(zip).writeAsBytesSync(ZipEncoder().encodeBytes(archive));

      await expectInvalid(_reader.open(zip), contains('comprimidos'));
    });

    test('limites de tamanho por arquivo e do pacote', () async {
      final zip = _zipOf({
        'manifest.json': track(),
        'audio/a.mp3': _bytes(1000, 1),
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
      final audio = _bytes(20000, 5);
      final zip = _zipOf({'manifest.json': track(), 'audio/a.mp3': audio});
      final bytes = File(zip).readAsBytesSync();
      // O áudio está guardado sem compressão: acha o trecho e troca um byte.
      final at = _indexOf(bytes, audio.sublist(100, 140));
      expect(at, isNonNegative);
      bytes[at + 5] ^= 0xFF;
      File(zip).writeAsBytesSync(bytes);

      Object? failure;
      try {
        final package = await _reader.open(zip);
        await package.extractTo('audio/a.mp3', _path('adulterado.mp3'));
      } on ArgyError catch (error) {
        failure = error;
      }

      expect(failure, isA<ArgyInvalidInputError>());
      expect(File(_path('adulterado.mp3')).existsSync(), isFalse);
    });

    test('zip com a mesma entrada duas vezes', () async {
      final path = _path('duplicado.zip');
      // O `Archive` já descarta nomes repetidos; o codificador em disco não.
      final encoder = ZipFileEncoder()
        ..create(path, level: ZipFileEncoder.store)
        ..addArchiveFile(ArchiveFile.bytes('manifest.json', track()))
        ..addArchiveFile(ArchiveFile.bytes('audio/a.mp3', _bytes(100, 1)))
        ..addArchiveFile(ArchiveFile.bytes('audio/a.mp3', _bytes(100, 2)))
        ..closeSync();
      expect(File(path).existsSync(), isTrue);
      expect(encoder, isNotNull);

      await expectInvalid(_reader.open(path), contains('repete'));
    });

    test('diretório com o nome de uma entrada listada não conta', () async {
      final path = _path('pasta.zip');
      final archive = Archive()
        ..addFile(ArchiveFile.bytes('manifest.json', track()))
        ..addFile(ArchiveFile.directory('audio/a.mp3'));
      File(path).writeAsBytesSync(ZipEncoder().encodeBytes(archive, level: 0));

      await expectInvalid(_reader.open(path), contains('audio/a.mp3'));
    });
  });
}

int _indexOf(List<int> haystack, List<int> needle) {
  for (var i = 0; i <= haystack.length - needle.length; i++) {
    var match = true;
    for (var j = 0; j < needle.length && match; j++) {
      match = haystack[i + j] == needle[j];
    }
    if (match) return i;
  }
  return -1;
}
