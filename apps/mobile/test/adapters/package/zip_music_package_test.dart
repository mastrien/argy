import 'dart:io';

import 'package:argy/adapters/package/zip_music_package_reader.dart';
import 'package:argy/adapters/package/zip_music_package_writer.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:argy/services/download_cancel_token.dart';
import 'package:argy/services/music_package_ports.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/package_test_data.dart';
import '../../support/zip_package_fixtures.dart';

const ZipMusicPackageWriter _writer = ZipMusicPackageWriter();
const ZipMusicPackageReader _reader = ZipMusicPackageReader();

void main() {
  useTempPackageDirectory();

  group('gravar e ler um pacote', () {
    late String zip;
    late List<int> audioA;
    late List<int> coverA;
    late List<int> audioB;

    Future<void> writeSample({PackageProgress? onProgress}) async {
      audioA = sampleBytes(200000, 1);
      coverA = sampleBytes(3000, 2);
      audioB = sampleBytes(50000, 3);
      zip = packageTestPath('pacote.zip');
      await _writer.write(
        zip,
        packageManifest([packageTrack('a', hasCover: true), packageTrack('b')]),
        [
          PackageSourceFile(
            entry: 'audio/a.mp3',
            localPath: await writeSourceFile('a.mp3', audioA),
          ),
          PackageSourceFile(
            entry: 'covers/a.jpg',
            localPath: await writeSourceFile('a.jpg', coverA),
          ),
          PackageSourceFile(
            entry: 'audio/b.mp3',
            localPath: await writeSourceFile('b.mp3', audioB),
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
      await package.extractTo('audio/a.mp3', packageTestPath('saida-a.mp3'));
      await package.extractTo('covers/a.jpg', packageTestPath('saida-a.jpg'));
      await package.extractTo('audio/b.mp3', packageTestPath('saida-b.mp3'));
      expect(File(packageTestPath('saida-a.mp3')).readAsBytesSync(), audioA);
      expect(File(packageTestPath('saida-a.jpg')).readAsBytesSync(), coverA);
      expect(File(packageTestPath('saida-b.mp3')).readAsBytesSync(), audioB);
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
      final target = packageTestPath('quebrado.zip');

      await expectLater(
        _writer.write(
          target,
          packageManifest([packageTrack('a')]),
          [
            PackageSourceFile(
              entry: 'audio/a.mp3',
              localPath: packageTestPath('nao-existe.mp3'),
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
          packageTestPath('cancelado.zip'),
          packageManifest([packageTrack('a')]),
          [
            PackageSourceFile(
              entry: 'audio/a.mp3',
              localPath: await writeSourceFile('a.mp3', [1]),
            ),
          ],
          cancelToken: token,
        ),
        throwsA(isA<DownloadCancelled>()),
      );

      expect(File(packageTestPath('cancelado.zip')).existsSync(), isFalse);
    });

    test('cancelar no meio interrompe e apaga o parcial', () async {
      final token = DownloadCancelToken();
      final reported = <int>[];
      final files = [
        for (var i = 0; i < 40; i++)
          PackageSourceFile(
            entry: 'audio/f$i.mp3',
            localPath: await writeSourceFile(
              'f$i.mp3',
              sampleBytes(2000000, i),
            ),
          ),
      ];
      final manifest = packageManifest([
        for (var i = 0; i < 40; i++) packageTrack('f$i'),
      ]);

      await expectLater(
        _writer.write(
          packageTestPath('grande.zip'),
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

      expect(File(packageTestPath('grande.zip')).existsSync(), isFalse);
    });

    test('extração cancelada apaga o arquivo parcial', () async {
      await writeSample();
      final package = await _reader.open(zip);
      final token = DownloadCancelToken()..cancel();

      await expectLater(
        package.extractTo(
          'audio/a.mp3',
          packageTestPath('x.mp3'),
          cancelToken: token,
        ),
        throwsA(isA<DownloadCancelled>()),
      );

      expect(File(packageTestPath('x.mp3')).existsSync(), isFalse);
    });

    test('pedir uma entrada que não está no manifesto é recusado', () async {
      await writeSample();
      final package = await _reader.open(zip);

      await expectInvalid(
        package.extractTo('manifest.json', packageTestPath('m.json')),
        contains('não tem'),
      );
      await expectInvalid(
        package.extractTo('../fora.mp3', packageTestPath('f.mp3')),
        contains('não tem'),
      );
    });
  });
}
